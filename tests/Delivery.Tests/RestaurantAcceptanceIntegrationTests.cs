using Delivery.BuildingBlocks;
using Delivery.Contracts;
using Delivery.Modules.Orders;
using Delivery.Modules.Payments;
using Delivery.Modules.Pricing;

namespace Delivery.Tests;

public sealed partial class MvpIntegrationTests
{
    private async Task<OrderView> NewRestaurantOrder(DeliveryScenario s)
    {
        var quote=await Service<PricingService>().QuoteAsync(s.Customer.User.Id,s.Quote.Address.Id,s.Order.BranchId,
            s.Quote.Lines.Select(line=>new BasketLine(line.ProductId,line.Quantity,line.Modifiers.Select(m=>m.Id).ToArray())).ToArray(),null,0,Ct);
        var order=await Service<OrderService>().PlaceAsync(CallerFor(s.Customer),new(Guid.NewGuid(),quote.Id,"card",ModuleSql.Encode(new CardToken("sandbox-approved","visa",null))),Ct);
        await Drain();return await Service<OrderService>().GetAsync(order.Id,Ct);
    }

    [Fact]
    public async Task Restaurant_cannot_accept_expired_order_even_before_expiry_worker_runs()
    {
        var s=await PrepareDelivery("card",assign:false);var orders=Service<OrderService>();var order=await NewRestaurantOrder(s);
        Assert.Equal("confirmed",order.State);Assert.NotNull(order.AcceptBy);
        Assert.Equal(order.AcceptBy,Assert.Single(await orders.ListAsync(s.Owner,s.Order.BranchId,Ct),o=>o.Id==order.Id).AcceptBy);
        await using(var query=fixture.Source.CreateCommand("UPDATE orders.orders SET accept_by=clock_timestamp()-interval '1 second' WHERE id=@id"))
        {query.Parameters.AddWithValue("id",order.Id);await query.ExecuteNonQueryAsync();}
        var error=await Assert.ThrowsAsync<ApiException>(()=>orders.ActionAsync(s.Owner,order.Id,new(Guid.NewGuid(),"accepted","late restaurant acceptance"),Ct));
        Assert.Equal(409,error.StatusCode);Assert.Equal("acceptance_expired",error.Code);
        Assert.Equal("confirmed",(await orders.GetAsync(order.Id,Ct)).State);
        await orders.ExpireAcceptanceAsync(Ct);await orders.ExpireAcceptanceAsync(Ct);await Drain();
        Assert.Equal("cancelled",(await orders.GetAsync(order.Id,Ct)).State);
        Assert.Equal("cancelled",(await Service<PaymentService>().InfoAsync(order.Id,Ct)).State);
        await using var count=fixture.Source.CreateCommand("SELECT count(*) FROM orders.transitions WHERE order_id=@id AND to_state='cancelled'");count.Parameters.AddWithValue("id",order.Id);
        Assert.Equal(1L,(long)(await count.ExecuteScalarAsync())!);
    }

    [Fact]
    public async Task Timely_acceptance_replay_survives_deadline_and_is_not_cancelled_by_worker()
    {
        var s=await PrepareDelivery("card",assign:false);var orders=Service<OrderService>();var order=await NewRestaurantOrder(s);
        var request=new OrderAction(Guid.NewGuid(),"accepted","accepted from kitchen");
        await orders.ActionAsync(s.Owner,order.Id,request,Ct);
        await using(var query=fixture.Source.CreateCommand("UPDATE orders.orders SET accept_by=clock_timestamp()-interval '1 second' WHERE id=@id"))
        {query.Parameters.AddWithValue("id",order.Id);await query.ExecuteNonQueryAsync();}
        await orders.ActionAsync(s.Owner,order.Id,request,Ct);await orders.ExpireAcceptanceAsync(Ct);
        var accepted=await orders.GetAsync(order.Id,Ct);Assert.Equal("accepted",accepted.State);Assert.NotNull(accepted.AcceptedAt);
        Assert.Equal(accepted.AcceptedAt,Assert.Single(await orders.ListAsync(s.Owner,s.Order.BranchId,Ct),o=>o.Id==order.Id).AcceptedAt);
        await using var count=fixture.Source.CreateCommand("SELECT count(*) FROM orders.transitions WHERE order_id=@id AND to_state='accepted'");count.Parameters.AddWithValue("id",order.Id);
        Assert.Equal(1L,(long)(await count.ExecuteScalarAsync())!);
    }
}
