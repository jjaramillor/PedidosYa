using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Delivery.Contracts;
using Delivery.Modules.Configuration;
using Delivery.Modules.Customers;
using Delivery.Modules.Identity;
using Microsoft.Extensions.DependencyInjection;

namespace Delivery.Tests;

public sealed class AccountCustomerIntegrationTests(IntegrationFixture fixture) : IClassFixture<IntegrationFixture>
{
    private static readonly CancellationToken Ct = CancellationToken.None;
    private async Task Drain() { while (await fixture.Dispatcher.DispatchOneAsync(Ct)) { } }
    // Exercise real HTTP JWT validation without moving tokens into the future.
    private async Task ReleaseCooldown()
    {
        await using var command=fixture.Source.CreateCommand("UPDATE identity.otp_challenges SET created_at=created_at-interval '61 seconds'");
        await command.ExecuteNonQueryAsync(Ct);
    }
    private async Task<AuthSession> Register(string email)
    {
        using var response = await fixture.Client.PostAsJsonAsync("/api/v1/identity/otp/request", new RequestOtp(email,"Cuenta QA",true,AcceptPrivacy:true));
        response.EnsureSuccessStatusCode();
        var challenge = (await response.Content.ReadFromJsonAsync<OtpChallenge>())!;
        await Drain();
        using var verified = await fixture.Client.PostAsJsonAsync("/api/v1/identity/otp/verify",new VerifyOtp(challenge.ChallengeId,fixture.Sender.Codes[email]));
        verified.EnsureSuccessStatusCode();
        return (await verified.Content.ReadFromJsonAsync<AuthSession>())!;
    }
    private HttpClient Client(AuthSession session)
    {
        var client = fixture.Factory.CreateClient();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer",session.AccessToken);
        return client;
    }

    [Fact]
    public async Task Resend_metadata_and_cooldown_do_not_destroy_the_delivered_challenge()
    {
        await fixture.ResetAsync();
        var request = new RequestOtp("otp@account.test","OTP QA",true,AcceptPrivacy:true);
        using var response = await fixture.Client.PostAsJsonAsync("/api/v1/identity/otp/request",request);
        Assert.Equal(HttpStatusCode.Accepted,response.StatusCode);
        var challenge = (await response.Content.ReadFromJsonAsync<OtpChallenge>())!;
        Assert.Equal(60,challenge.RetryAfterSeconds);
        await Drain(); var firstCode = fixture.Sender.Codes[request.Email];
        using var tooSoon = await fixture.Client.PostAsJsonAsync("/api/v1/identity/otp/request",request);
        Assert.Equal(HttpStatusCode.TooManyRequests,tooSoon.StatusCode);
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM identity.otp_challenges WHERE consumed_at IS NULL"));
        using var verified = await fixture.Client.PostAsJsonAsync("/api/v1/identity/otp/verify",new VerifyOtp(challenge.ChallengeId,firstCode));
        Assert.Equal(HttpStatusCode.OK,verified.StatusCode);
        await ReleaseCooldown();
        using var resend = await fixture.Client.PostAsJsonAsync("/api/v1/identity/login",new RequestLogin(request.Email));
        Assert.Equal(HttpStatusCode.Accepted,resend.StatusCode);
        Assert.NotEqual(challenge.ChallengeId,(await resend.Content.ReadFromJsonAsync<OtpChallenge>())!.ChallengeId);
    }

    [Fact]
    public async Task Recovery_by_HTTP_revokes_previous_devices_but_preserves_another_account()
    {
        await fixture.ResetAsync();
        var old = await Register("recovery@account.test"); var other = await Register("other@account.test");
        await ReleaseCooldown();
        using var recovery = await fixture.Client.PostAsJsonAsync("/api/v1/identity/recovery",new RequestLogin(old.User.Email,"Navegador recuperado"));
        Assert.Equal(HttpStatusCode.Accepted,recovery.StatusCode);
        var challenge = (await recovery.Content.ReadFromJsonAsync<OtpChallenge>())!;
        // Requesting recovery alone cannot sign a victim out.
        using var oldClient = Client(old);
        Assert.Equal(HttpStatusCode.OK,(await oldClient.GetAsync("/api/v1/identity/me")).StatusCode);
        await Drain();
        using var verified = await fixture.Client.PostAsJsonAsync("/api/v1/identity/otp/verify",new VerifyOtp(challenge.ChallengeId,fixture.Sender.Codes[old.User.Email]));
        var renewed = (await verified.Content.ReadFromJsonAsync<AuthSession>())!;
        Assert.Equal(old.User.Id,renewed.User.Id);
        Assert.Equal(HttpStatusCode.Unauthorized,(await oldClient.GetAsync("/api/v1/identity/me")).StatusCode);
        using var otherClient = Client(other); using var newClient = Client(renewed);
        Assert.Equal(HttpStatusCode.OK,(await otherClient.GetAsync("/api/v1/identity/me")).StatusCode);
        Assert.Equal(HttpStatusCode.OK,(await newClient.GetAsync("/api/v1/identity/me")).StatusCode);
        using var unknown = await fixture.Client.PostAsJsonAsync("/api/v1/identity/recovery",new RequestLogin("unknown@account.test"));
        Assert.Equal(HttpStatusCode.Accepted,unknown.StatusCode);
        await Drain(); Assert.False(fixture.Sender.Codes.ContainsKey("unknown@account.test"));
    }

    [Fact]
    public async Task Device_revocation_is_owned_and_immediate_without_closing_other_sessions()
    {
        await fixture.ResetAsync(); var first = await Register("devices@account.test");
        await ReleaseCooldown();
        var second = await Register("devices@account.test"); var other = await Register("stranger@account.test");
        using var ownerClient = Client(first); using var secondClient = Client(second); using var stranger = Client(other);
        var sessions = await ownerClient.GetFromJsonAsync<SessionInfo[]>("/api/v1/identity/sessions");
        Assert.Equal(2,sessions!.Length); Assert.DoesNotContain(sessions,s=>s.Id==other.SessionId);
        Assert.Equal(HttpStatusCode.NoContent,(await stranger.DeleteAsync("/api/v1/identity/sessions/"+second.SessionId)).StatusCode);
        Assert.Equal(HttpStatusCode.OK,(await secondClient.GetAsync("/api/v1/identity/me")).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent,(await ownerClient.DeleteAsync("/api/v1/identity/sessions/"+second.SessionId)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized,(await secondClient.GetAsync("/api/v1/identity/me")).StatusCode);
        Assert.Equal(HttpStatusCode.OK,(await ownerClient.GetAsync("/api/v1/identity/me")).StatusCode);
    }

    private async Task<HttpClient> Browser(AuthSession session)
    {
        var browser=fixture.Factory.CreateClient();
        using var csrf=await browser.GetAsync("/api/v1/identity/browser/csrf");
        var antiCookie=csrf.Headers.GetValues("Set-Cookie").Single().Split(';')[0];
        browser.DefaultRequestHeaders.Add("Cookie",antiCookie+"; delivery.access="+session.AccessToken);
        return browser;
    }
    private static async Task AddCsrf(HttpClient browser)
    {
        var token=await browser.GetFromJsonAsync<JsonElement>("/api/v1/identity/browser/csrf");
        browser.DefaultRequestHeaders.Add("X-CSRF-TOKEN",token.GetProperty("token").GetString());
    }

    [Theory]
    [InlineData("privacy")]
    [InlineData("terms")]
    public async Task Browser_withdrawal_requires_CSRF_clears_cookies_and_revokes_all_devices(string kind)
    {
        await fixture.ResetAsync();var first=await Register("withdraw@account.test");
        await ReleaseCooldown();var second=await Register(first.User.Email);
        using var browser=await Browser(first);
        var status=await browser.GetFromJsonAsync<JsonElement>("/api/v1/identity/browser/status");
        Assert.Equal(first.SessionId.ToString(),status.GetProperty("sessionId").GetString());
        var request=new ConsentChange(kind,"2026-10",false);
        Assert.Equal(HttpStatusCode.BadRequest,(await browser.PostAsJsonAsync("/api/v1/identity/browser/withdraw-consent",request)).StatusCode);
        await AddCsrf(browser);
        using var invalid=await browser.PostAsJsonAsync("/api/v1/identity/browser/withdraw-consent",request with {Version="obsolete"});
        Assert.Equal(HttpStatusCode.BadRequest,invalid.StatusCode);Assert.False(invalid.Headers.Contains("Set-Cookie"));
        using var result=await browser.PostAsJsonAsync("/api/v1/identity/browser/withdraw-consent",request);
        Assert.Equal(HttpStatusCode.NoContent,result.StatusCode);
        Assert.Equal(2,result.Headers.GetValues("Set-Cookie").Count(c=>c.StartsWith("delivery.")&&c.Contains("expires=")));
        using var device=Client(second);
        Assert.Equal(HttpStatusCode.Unauthorized,(await device.GetAsync("/api/v1/identity/me")).StatusCode);
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM identity.users WHERE status='deactivated'"));
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM identity.consent_history WHERE NOT accepted"));
    }

    [Fact]
    public async Task Last_administrator_cannot_withdraw_required_consent_or_lose_browser_cookies()
    {
        await fixture.ResetAsync();var admin=await Register("admin@account.test");
        using(var scope=fixture.Factory.Services.CreateScope())await scope.ServiceProvider.GetRequiredService<RoleService>().BootstrapAdminAsync(admin.User.Email,Ct);
        using var browser=await Browser(admin);await AddCsrf(browser);
        using var result=await browser.PostAsJsonAsync("/api/v1/identity/browser/withdraw-consent",new ConsentChange("privacy","2026-10",false));
        Assert.Equal(HttpStatusCode.Conflict,result.StatusCode);Assert.False(result.Headers.Contains("Set-Cookie"));
        Assert.Equal(HttpStatusCode.OK,(await browser.GetAsync("/api/v1/identity/me")).StatusCode);
        Assert.Equal(0,await fixture.CountAsync("SELECT count(*) FROM identity.consent_history WHERE NOT accepted"));
    }

    [Fact]
    public async Task Address_edit_keeps_identifier_and_rejects_foreign_writes_and_invalid_coordinates()
    {
        await fixture.ResetAsync();var owner=await Register("address@account.test");var other=await Register("outsider@account.test");
        using var client=Client(owner);using var stranger=Client(other);
        var original=new SaveAddress("Casa","Calle QA","Piso 2",new(-12.1,-77.03));
        using var created=await client.PostAsJsonAsync("/api/v1/addresses",original);
        var id=(await created.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
        var changed=original with {Label="Oficina",Reference="Recepción",Location=new(-12.08,-77.04)};
        Assert.Equal(HttpStatusCode.OK,(await client.PutAsJsonAsync("/api/v1/addresses/"+id,changed)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound,(await stranger.PutAsJsonAsync("/api/v1/addresses/"+id,original)).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest,(await client.PutAsJsonAsync("/api/v1/addresses/"+id,changed with {Location=new(91,0)})).StatusCode);
        var address=Assert.Single((await client.GetFromJsonAsync<AddressSnapshot[]>("/api/v1/addresses"))!);
        Assert.Equal(id,address.Id);Assert.Equal("Oficina",address.Label);Assert.Equal("Recepción",address.Reference);
        Assert.Empty((await stranger.GetFromJsonAsync<AddressSnapshot[]>("/api/v1/addresses"))!);
        Assert.Equal(HttpStatusCode.NoContent,(await stranger.DeleteAsync("/api/v1/addresses/"+id)).StatusCode);
        Assert.Equal(0,await fixture.CountAsync("SELECT count(*) FROM platform.audit WHERE action='address.deleted'"));
        Assert.Equal(HttpStatusCode.NoContent,(await client.DeleteAsync("/api/v1/addresses/"+id)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent,(await client.DeleteAsync("/api/v1/addresses/"+id)).StatusCode);
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM platform.audit WHERE action='address.deleted'"));
    }

    [Fact]
    public async Task Coverage_includes_boundary_excludes_holes_and_inactive_zones_and_selects_smallest_overlap()
    {
        await fixture.ResetAsync();var session=await Register("coverage@account.test");
        var caller=new Delivery.BuildingBlocks.Caller(session.User.Id,false,"coverage-test",["configuration.manage"]);
        using var scope=fixture.Factory.Services.CreateScope();var zones=scope.ServiceProvider.GetRequiredService<ConfigurationService>();
        var polygon="""{"type":"Polygon","coordinates":[[[-78,-13],[-76,-13],[-76,-11],[-78,-11],[-78,-13]],[[-77.6,-12.6],[-77.6,-12.4],[-77.4,-12.4],[-77.4,-12.6],[-77.6,-12.6]]]}""";
        var zone=new SaveZone("Zona amplia QA",polygon,true,500,100,100,1500,400,60,true,"cobertura QA");
        var wide=Guid.NewGuid();await zones.SaveAsync(caller,wide,zone,Ct);
        using var client=Client(session);
        Assert.Equal(HttpStatusCode.OK,(await client.PostAsJsonAsync("/api/v1/coverage",new Coordinate(-12,-78))).StatusCode);
        Assert.Equal(HttpStatusCode.UnprocessableEntity,(await client.PostAsJsonAsync("/api/v1/coverage",new Coordinate(-12.5,-77.5))).StatusCode);
        Assert.Equal(HttpStatusCode.UnprocessableEntity,(await client.PostAsJsonAsync("/api/v1/coverage",new Coordinate(0,0))).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest,(await client.PostAsJsonAsync("/api/v1/coverage",new Coordinate(91,0))).StatusCode);
        var small=Guid.NewGuid();var smaller=zone with {Name="Zona pequeña QA",PolygonGeoJson="""{"type":"Polygon","coordinates":[[[-77.2,-12.2],[-76.8,-12.2],[-76.8,-11.8],[-77.2,-11.8],[-77.2,-12.2]]]}"""};
        await zones.SaveAsync(caller,small,smaller,Ct);
        using var overlap=await client.PostAsJsonAsync("/api/v1/coverage",new Coordinate(-12,-77));
        Assert.Equal(small,(await overlap.Content.ReadFromJsonAsync<CoverageSnapshot>())!.ZoneId);
        await zones.SaveAsync(caller,small,smaller with {Active=false},Ct);
        using var fallback=await client.PostAsJsonAsync("/api/v1/coverage",new Coordinate(-12,-77));
        Assert.Equal(wide,(await fallback.Content.ReadFromJsonAsync<CoverageSnapshot>())!.ZoneId);
        await zones.SaveAsync(caller,wide,zone with {Active=false},Ct);
        Assert.Equal(HttpStatusCode.UnprocessableEntity,(await client.PostAsJsonAsync("/api/v1/coverage",new Coordinate(-12,-77))).StatusCode);
    }
}
