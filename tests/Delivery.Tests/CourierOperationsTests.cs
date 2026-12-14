using System.Net.Http.Headers;
using System.Net.Http.Json;
using Delivery.BuildingBlocks;
using Delivery.Modules.Deliveries;
using Delivery.Modules.Dispatch;
using Npgsql;

namespace Delivery.Tests;
public sealed partial class MvpIntegrationTests
{
    [Fact]
    public async Task Courier_pause_needs_no_location_preserves_assignment_and_is_idempotent()
    {
        var s=await PrepareDelivery("card");
        var dispatch=Service<DispatchService>();
        var before=await dispatch.ProfileAsync(s.Courier.Id,Ct);
        Assert.True(before!.Available);
        Assert.NotNull(before.ZoneId);Assert.NotNull(before.Location);Assert.NotNull(before.LocatedAt);
        using var client=fixture.Factory.CreateClient();
        client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.CourierSession.AccessToken);
        for(var i=0;i<2;i++)Assert.True((await client.PostAsJsonAsync("/api/v1/couriers/pause",new{})).IsSuccessStatusCode);
        var after=await dispatch.ProfileAsync(s.Courier.Id,Ct);
        Assert.False(after!.Available);Assert.Equal(before.Location,after.Location);Assert.Equal(before.LocatedAt,after.LocatedAt);
        Assert.Equal(s.Courier.Id,await dispatch.AssignedAsync(s.Order.Id,Ct));
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM platform.audit WHERE action='courier.paused'"));
        await dispatch.AvailabilityAsync(s.Courier,new(true,before.ZoneId!.Value,before.Location!),Ct);
        Assert.True((await dispatch.ProfileAsync(s.Courier.Id,Ct))!.Available);
    }
    [Fact]
    public async Task Finished_delivery_history_is_private_paginated_and_excluded_from_active_list()
    {
        var s=await CompleteCardDelivery();var deliveries=Service<DeliveryService>();
        Assert.DoesNotContain(s.Order.Id,await deliveries.ActiveOrdersAsync(s.Courier.Id,Ct));
        var tied=Guid.NewGuid();
        await using(var db=await fixture.Source.OpenConnectionAsync(Ct))
        await using(var command=new NpgsqlCommand("""
            INSERT INTO deliveries.deliveries(order_id,courier_id,state,pickup_pin,drop_pin,updated_at)
            SELECT @id,courier_id,'returned',pickup_pin,drop_pin,updated_at FROM deliveries.deliveries WHERE order_id=@order
            """,db))
        {command.Parameters.AddWithValue("id",tied);command.Parameters.AddWithValue("order",s.Order.Id);await command.ExecuteNonQueryAsync(Ct);}
        using var client=fixture.Factory.CreateClient();
        client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.CourierSession.AccessToken);
        var first=await client.GetFromJsonAsync<DeliveryHistoryPage>("/api/v1/couriers/history?limit=1");
        Assert.Single(first!.Items);Assert.NotNull(first.NextId);
        var second=await deliveries.HistoryAsync(s.Courier.Id,1,first.NextAt,first.NextId,Ct);
        Assert.Single(second.Items);Assert.Null(second.NextId);
        Assert.Equal(2,first.Items.Concat(second.Items).Select(x=>x.OrderId).Distinct().Count());
        Assert.Empty((await deliveries.HistoryAsync(s.Customer.User.Id,20,null,null,Ct)).Items);
        await Assert.ThrowsAsync<ApiException>(()=>deliveries.HistoryAsync(s.Courier.Id,101,null,null,Ct));
        await Assert.ThrowsAsync<ApiException>(()=>deliveries.HistoryAsync(s.Courier.Id,20,null,tied,Ct));
    }
}
