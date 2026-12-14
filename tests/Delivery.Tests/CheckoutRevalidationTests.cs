using Delivery.BuildingBlocks;
using Delivery.Contracts;
using Delivery.Modules.Configuration;
using Delivery.Modules.Merchants;
using Delivery.Modules.Orders;
using Delivery.Modules.Payments;
using Delivery.Modules.Pricing;

namespace Delivery.Tests;
public sealed partial class MvpIntegrationTests
{
    private async Task<QuoteSnapshot> LaunchQuote(DeliveryScenario s)=>await Service<PricingService>().QuoteAsync(s.Customer.User.Id,s.Quote.Address.Id,s.Order.BranchId,
        s.Quote.Lines.Select(l=>new BasketLine(l.ProductId,l.Quantity,l.Modifiers.Select(m=>m.Id).ToArray())).ToArray(),null,0,Ct);

    [Theory]
    [InlineData("delivery")]
    [InlineData("distance")]
    [InlineData("service")]
    [InlineData("commission")]
    [InlineData("courier")]
    [InlineData("minimum")]
    [InlineData("location")]
    [InlineData("coverage")]
    public async Task Checkout_rejects_changed_conditions_before_consuming_quote(string change)
    {
        var s=await PrepareDelivery("card",assign:false);var pricing=Service<PricingService>();var quote=await LaunchQuote(s);
        var config=Service<ConfigurationService>();var zone=(ZoneInfo)Assert.Single(await config.ZonesAsync(Ct));
        if(change is "minimum" or "location")
        {
            await Service<MerchantService>().SaveBranchAsync(s.Owner,quote.Branch.MerchantId,quote.Branch.Id,
                new(quote.Branch.Name,change=="location"?new(-12.041,-77.041):quote.Branch.Location,
                    change=="minimum"?quote.Subtotal+1:quote.Branch.MinimumOrder,quote.Branch.PreparationMinutes,true,
                    Enumerable.Range(0,7).Select(day=>new OpeningWindow(day,0,1440)).ToArray(),null),Ct);
        }
        else if(change=="coverage")
            await config.SaveAsync(s.Admin,Guid.NewGuid(),zone.Configuration with {Name="Separate pickup coverage",
                PolygonGeoJson="{\"type\":\"Polygon\",\"coordinates\":[[[-77.045,-12.045],[-77.035,-12.045],[-77.035,-12.035],[-77.045,-12.035],[-77.045,-12.045]]]}",Reason="Coverage change"},Ct);
        else
            await config.SaveAsync(s.Admin,zone.Id,zone.Configuration with {
                DeliveryBase=zone.Configuration.DeliveryBase+(change=="delivery"?100:0),
                PerKilometer=zone.Configuration.PerKilometer+(change=="distance"?100:0),
                ServiceFee=zone.Configuration.ServiceFee+(change=="service"?100:0),
                CommissionBasisPoints=zone.Configuration.CommissionBasisPoints+(change=="commission"?100:0),
                CourierBase=zone.Configuration.CourierBase+(change=="courier"?100:0),Reason="Tariff change"},Ct);
        var error=await Assert.ThrowsAsync<ApiException>(()=>pricing.ConfirmAsync(s.Customer.User.Id,quote.Id,Guid.NewGuid(),Ct));
        Assert.Equal(409,error.StatusCode);
        Assert.Equal(change=="minimum"?"minimum_order_changed":change=="location"?"branch_changed":change=="coverage"?"coverage_changed":"tariffs_changed",error.Code);
        await using var query=fixture.Source.CreateCommand("SELECT consumed_by IS NULL FROM pricing.quotes WHERE id=@id");query.Parameters.AddWithValue("id",quote.Id);
        Assert.Equal(true,await query.ExecuteScalarAsync(Ct));
        Assert.Equal(quote.Total,(await pricing.ReadQuoteAsync(s.Customer.User.Id,quote.Id,Ct)).Total);
    }

    [Fact]
    public async Task Checkout_tariff_change_cancels_pending_order_without_payment_or_stock_reservation()
    {
        var s=await PrepareDelivery("card",assign:false);var quote=await LaunchQuote(s);
        var config=Service<ConfigurationService>();var zone=(ZoneInfo)Assert.Single(await config.ZonesAsync(Ct));
        var products=Service<MerchantService>();var before=(await products.ProductsAsync(s.Order.BranchId,[],Ct)).Single().Stock;
        var orders=Service<OrderService>();
        var order=await orders.PlaceAsync(CallerFor(s.Customer),new(Guid.NewGuid(),quote.Id,"card",ModuleSql.Encode(new CardToken("sandbox-approved","visa",null))),Ct);
        await config.SaveAsync(s.Admin,zone.Id,zone.Configuration with {ServiceFee=zone.Configuration.ServiceFee+100,Reason="Changed before checkout worker"},Ct);
        await orders.ProcessCheckoutAsync(order.Id,Ct);await Drain();
        Assert.Equal("cancelled",(await orders.GetAsync(order.Id,Ct)).State);
        Assert.Equal(before,(await products.ProductsAsync(s.Order.BranchId,[],Ct)).Single().Stock);
        await using var query=fixture.Source.CreateCommand("SELECT count(*) FROM payments.payments WHERE order_id=@id");query.Parameters.AddWithValue("id",order.Id);
        Assert.Equal(0L,await query.ExecuteScalarAsync(Ct));
        var refreshed=await LaunchQuote(s);
        Assert.Equal(quote.Total+100,refreshed.Total);
    }

    [Fact]
    public async Task Confirmed_quote_retry_preserves_frozen_amounts_after_tariff_change()
    {
        var s=await PrepareDelivery("card",assign:false);
        var before=await Service<OrderService>().GetAsync(s.Order.Id,Ct);
        var config=Service<ConfigurationService>();var zone=(ZoneInfo)Assert.Single(await config.ZonesAsync(Ct));
        await config.SaveAsync(s.Admin,zone.Id,zone.Configuration with {DeliveryBase=zone.Configuration.DeliveryBase+100,Reason="After accepted checkout"},Ct);
        var replay=await Service<PricingService>().ConfirmAsync(s.Customer.User.Id,s.Quote.Id,s.Order.Id,Ct);
        Assert.Equal(s.Quote.Total,replay.Total);
        Assert.Equal(before.State,(await Service<OrderService>().GetAsync(s.Order.Id,Ct)).State);
    }
}
