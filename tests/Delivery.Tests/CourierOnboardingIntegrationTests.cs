using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Delivery.BuildingBlocks;
using Delivery.Modules.Configuration;
using Delivery.Modules.Dispatch;
using Delivery.Modules.Identity;
using Microsoft.Extensions.DependencyInjection;

namespace Delivery.Tests;

public sealed class CourierOnboardingIntegrationTests(IntegrationFixture fixture) : IClassFixture<IntegrationFixture>
{
    private static readonly CancellationToken Ct=CancellationToken.None;
    private async Task<AuthSession> Register(string email)
    {
        using var scope=fixture.Factory.Services.CreateScope();var identity=scope.ServiceProvider.GetRequiredService<IdentityService>();
        var challenge=await identity.RequestAsync(new(email,"Repartidor QA",true,AcceptPrivacy:true),"onboarding-test",Ct);
        while(await fixture.Dispatcher.DispatchOneAsync(Ct)) { }
        return await identity.VerifyAsync(new(challenge.ChallengeId,fixture.Sender.Codes[email]),"onboarding-test",Ct);
    }
    private HttpClient Client(AuthSession session)
    {
        var client=fixture.Factory.CreateClient();client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",session.AccessToken);return client;
    }
    private static async Task<string> Upload(HttpClient client)
    {
        using var form=new MultipartFormDataContent();
        var content=new ByteArrayContent(Convert.FromBase64String("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aXioAAAAASUVORK5CYII="));
        content.Headers.ContentType=new MediaTypeHeaderValue("image/png");form.Add(content,"file","documento-ficticio.png");
        using var response=await client.PostAsync("/api/v1/documents",form);response.EnsureSuccessStatusCode();
        return (await response.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetString()!;
    }
    private static async Task<CourierProfile?> Profile(HttpClient client)
    {
        var response=await client.GetFromJsonAsync<JsonElement>("/api/v1/couriers/profile");
        return response.GetProperty("profile").Deserialize<CourierProfile>(new JsonSerializerOptions(JsonSerializerDefaults.Web));
    }
    private async Task<HttpClient> Admin()
    {
        var session=await Register("admin@courier.test");using var scope=fixture.Factory.Services.CreateScope();
        await scope.ServiceProvider.GetRequiredService<RoleService>().BootstrapAdminAsync(session.User.Email,Ct);return Client(session);
    }

    [Fact]
    public async Task Concurrent_application_retries_are_idempotent_and_pending_changes_are_rejected()
    {
        await fixture.ResetAsync();var session=await Register("owner@courier.test");using var client=Client(session);
        Assert.Null(await Profile(client));var doc=await Upload(client);var request=new CourierApplication("bicycle",[doc]);
        var responses=await Task.WhenAll(Enumerable.Range(0,3).Select(_=>client.PostAsJsonAsync("/api/v1/couriers/apply",request)));
        foreach(var response in responses){using(response)Assert.Equal(HttpStatusCode.NoContent,response.StatusCode);}
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM platform.audit WHERE action='courier.applied'"));
        Assert.Equal(HttpStatusCode.Conflict,(await client.PostAsJsonAsync("/api/v1/couriers/apply",request with {Vehicle="car"})).StatusCode);
        var profile=(await Profile(client))!;Assert.Equal(session.User.Id,profile.Id);Assert.Equal("pending",profile.Status);Assert.Equal("bicycle",profile.Vehicle);Assert.Equal(doc,Assert.Single(profile.DocumentIds));
        Assert.Equal(HttpStatusCode.BadRequest,(await client.PostAsJsonAsync("/api/v1/couriers/apply",request with {DocumentIds=[doc,doc]})).StatusCode);
    }

    [Fact]
    public async Task Profiles_and_documents_remain_private_and_foreign_attachments_are_rejected()
    {
        await fixture.ResetAsync();var owner=await Register("owner@courier.test");var other=await Register("other@courier.test");
        using var client=Client(owner);using var stranger=Client(other);var doc=await Upload(client);
        Assert.Equal(HttpStatusCode.BadRequest,(await stranger.PostAsJsonAsync("/api/v1/couriers/apply",new CourierApplication("car",[doc]))).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent,(await client.PostAsJsonAsync("/api/v1/couriers/apply",new CourierApplication("bicycle",[doc]))).StatusCode);
        Assert.Null(await Profile(stranger));
        Assert.Equal(HttpStatusCode.NotFound,(await stranger.GetAsync("/api/v1/documents/"+doc)).StatusCode);
        Assert.Equal(HttpStatusCode.OK,(await client.GetAsync("/api/v1/documents/"+doc)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden,(await stranger.GetAsync("/api/v1/admin/couriers")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized,(await fixture.Client.GetAsync("/api/v1/couriers/profile")).StatusCode);
    }

    [Fact]
    public async Task Review_suspension_and_reactivation_preserve_documents_and_require_explicit_availability()
    {
        await fixture.ResetAsync();var session=await Register("owner@courier.test");using var client=Client(session);using var admin=await Admin();var doc=await Upload(client);
        Assert.Equal(HttpStatusCode.NoContent,(await client.PostAsJsonAsync("/api/v1/couriers/apply",new CourierApplication("bicycle",[doc]))).StatusCode);
        using var scope=fixture.Factory.Services.CreateScope();var zones=scope.ServiceProvider.GetRequiredService<ConfigurationService>();var zone=Guid.NewGuid();
        await zones.SaveAsync(new(Guid.Empty,true,"onboarding-test"),zone,new("Zona QA","""{"type":"Polygon","coordinates":[[[-78,-13],[-76,-13],[-76,-11],[-78,-11],[-78,-13]]]}""",true,500,100,100,1500,400,60,true,"QA"),Ct);
        var availability=new CourierAvailability(true,zone,new(-12,-77));
        Assert.Equal(HttpStatusCode.Forbidden,(await client.PutAsJsonAsync("/api/v1/couriers/availability",availability)).StatusCode);
        foreach(var status in new[]{"approved","suspended","approved"})
        {
            Assert.Equal(HttpStatusCode.Forbidden,(await client.PutAsJsonAsync($"/api/v1/admin/couriers/{session.User.Id}/decision",new CourierDecision(status,"QA"))).StatusCode);
            Assert.Equal(HttpStatusCode.NoContent,(await admin.PutAsJsonAsync($"/api/v1/admin/couriers/{session.User.Id}/decision",new CourierDecision(status,"Revisión QA "+status))).StatusCode);
            var profile=(await Profile(client))!;Assert.Equal(status,profile.Status);Assert.False(profile.Available);Assert.Equal(doc,Assert.Single(profile.DocumentIds));Assert.Equal("Revisión QA "+status,profile.DecisionReason);
            Assert.Equal(HttpStatusCode.Conflict,(await client.PostAsJsonAsync("/api/v1/couriers/apply",new CourierApplication("car",[doc]))).StatusCode);
            Assert.Equal(status=="approved"?HttpStatusCode.NoContent:HttpStatusCode.Forbidden,(await client.PutAsJsonAsync("/api/v1/couriers/availability",availability)).StatusCode);
        }
    }

    [Fact]
    public async Task Rejected_application_can_be_resubmitted_and_clears_previous_review()
    {
        await fixture.ResetAsync();var session=await Register("owner@courier.test");using var client=Client(session);using var admin=await Admin();var doc=await Upload(client);
        Assert.Equal(HttpStatusCode.NoContent,(await client.PostAsJsonAsync("/api/v1/couriers/apply",new CourierApplication("bicycle",[doc]))).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent,(await admin.PutAsJsonAsync($"/api/v1/admin/couriers/{session.User.Id}/decision",new CourierDecision("rejected","Documento requiere revisión"))).StatusCode);
        var newDoc=await Upload(client);
        Assert.Equal(HttpStatusCode.NoContent,(await client.PostAsJsonAsync("/api/v1/couriers/apply",new CourierApplication("motorbike",[newDoc]))).StatusCode);
        var profile=(await Profile(client))!;Assert.Equal("pending",profile.Status);Assert.Null(profile.DecisionReason);Assert.Equal("motorbike",profile.Vehicle);Assert.Equal(newDoc,Assert.Single(profile.DocumentIds));
        Assert.Equal(2,await fixture.CountAsync("SELECT count(*) FROM platform.audit WHERE action='courier.applied'"));
    }
}
