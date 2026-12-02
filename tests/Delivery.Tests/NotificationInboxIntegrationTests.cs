using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Delivery.BuildingBlocks;
using Delivery.Modules.Notifications;

namespace Delivery.Tests;

public sealed partial class MvpIntegrationTests
{
    [Fact]
    public async Task Batch_read_is_private_idempotent_and_does_not_read_later_notifications()
    {
        var s=await PrepareDelivery("card");var service=Service<NotificationService>();
        async Task<Guid[]> Ids(Guid user)
        {
            await using var query=fixture.Source.CreateCommand("SELECT id FROM notifications.messages WHERE user_id=@user ORDER BY created_at,id");query.Parameters.AddWithValue("user",user);
            await using var reader=await query.ExecuteReaderAsync();var ids=new List<Guid>();while(await reader.ReadAsync())ids.Add(reader.GetGuid(0));return ids.ToArray();
        }
        var mine=await Ids(s.Customer.User.Id);var foreign=await Ids(s.Owner.Id);Assert.NotEmpty(mine);Assert.NotEmpty(foreign);
        await service.RecordAsync(Guid.NewGuid(),s.Order.Id,"ready",Ct);
        using var client=fixture.Factory.CreateClient();client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.Customer.AccessToken);
        var snapshot=mine.Concat(foreign).ToArray();
        Assert.Equal(HttpStatusCode.NoContent,(await client.PostAsJsonAsync("/api/v1/notifications/read",new{ids=snapshot})).StatusCode);
        await using var first=fixture.Source.CreateCommand("SELECT read_at FROM notifications.messages WHERE id=@id");first.Parameters.AddWithValue("id",mine[0]);var timestamp=await first.ExecuteScalarAsync();
        await service.ReadManyAsync(s.Customer.User.Id,snapshot,Ct);
        Assert.Equal(timestamp,await first.ExecuteScalarAsync());
        await using var untouched=fixture.Source.CreateCommand("SELECT count(*) FROM notifications.messages WHERE read_at IS NULL AND (user_id=@owner OR (user_id=@customer AND NOT(id=ANY(@mine))))");
        untouched.Parameters.AddWithValue("owner",s.Owner.Id);untouched.Parameters.AddWithValue("customer",s.Customer.User.Id);untouched.Parameters.AddWithValue("mine",mine);
        Assert.Equal((long)foreign.Length+2,(long)(await untouched.ExecuteScalarAsync())!);
        Assert.Equal(400,(await Assert.ThrowsAsync<ApiException>(()=>service.ReadManyAsync(s.Customer.User.Id,[],Ct))).StatusCode);
        Assert.Equal(400,(await Assert.ThrowsAsync<ApiException>(()=>service.ReadManyAsync(s.Customer.User.Id,Enumerable.Repeat(Guid.NewGuid(),101).ToArray(),Ct))).StatusCode);
    }
}
