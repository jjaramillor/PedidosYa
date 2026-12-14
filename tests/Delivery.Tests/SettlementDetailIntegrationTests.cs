using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Delivery.BuildingBlocks;
using Delivery.Modules.Deliveries;
using Delivery.Modules.Ledger;
using Delivery.Modules.Payments;

namespace Delivery.Tests;
public sealed partial class MvpIntegrationTests
{
    [Theory]
    [InlineData("merchant")]
    [InlineData("courier")]
    public async Task Settlement_details_page_only_frozen_movements_and_enforce_account_access(string kind)
    {
        var s=await PrepareDelivery("card");await StartRoute(s);
        var pin=(await Service<DeliveryService>().GetAsync(CallerFor(s.Customer),s.Order.Id,Ct)).DeliveryPin;
        await Service<DeliveryService>().ActionAsync(s.Courier,s.Order.Id,new(Guid.NewGuid(),"delivered",pin,null,"delivery QA"),Ct);await Drain();
        await Service<PaymentService>().RefundAsync(s.Admin,s.Order.Id,new(Guid.NewGuid(),100,"partial adjustment QA"),Ct);await Drain();
        var account=kind=="merchant"?s.Quote.Branch.MerchantId:s.Courier.Id;
        var owner=kind=="merchant"?s.Owner:s.Courier;
        var ledger=Service<LedgerService>();var id=await ledger.CloseSettlementAsync(s.Admin,kind,account,Guid.NewGuid(),"settlement QA",Ct);
        var first=await ledger.SettlementAsync(owner,id,1,null,Ct);
        Assert.True(first.Consistent);Assert.Equal(2,first.MovementCount);Assert.Single(first.Movements);Assert.NotNull(first.NextCursor);
        var second=await ledger.SettlementAsync(owner,id,1,first.NextCursor,Ct);
        Assert.Single(second.Movements);Assert.Null(second.NextCursor);Assert.NotEqual(first.Movements[0].Id,second.Movements[0].Id);
        Assert.Equal(first.Settlement.Amount,first.Movements[0].Amount+second.Movements[0].Amount);
        Assert.Null(first.Settlement.PaidAt);
        await ledger.MarkPaidAsync(s.Admin,id,"QA-EXTERNAL-REFERENCE","external payment fixture",Ct);
        // Later refunds must remain outside the already closed settlement.
        await Service<PaymentService>().RefundAsync(s.Admin,s.Order.Id,new(Guid.NewGuid(),100,"later adjustment QA"),Ct);await Drain();
        var final=await ledger.SettlementAsync(owner,id,100,null,Ct);
        Assert.Equal(2,final.MovementCount);Assert.Equal(first.Settlement.Amount,final.MovementTotal);Assert.True(final.Consistent);
        Assert.NotNull(final.Settlement.PaidAt);Assert.Equal("QA-EXTERNAL-REFERENCE",final.Settlement.ExternalReference);
        Assert.Equal(403,(await Assert.ThrowsAsync<ApiException>(()=>ledger.SettlementAsync(CallerFor(s.Customer),id,50,null,Ct))).StatusCode);
        Assert.Equal(400,(await Assert.ThrowsAsync<ApiException>(()=>ledger.SettlementAsync(owner,id,101,null,Ct))).StatusCode);
        Assert.Equal(404,(await Assert.ThrowsAsync<ApiException>(()=>ledger.SettlementAsync(owner,Guid.NewGuid(),50,null,Ct))).StatusCode);
        using var client=fixture.Factory.CreateClient();client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",kind=="merchant"?s.OwnerSession.AccessToken:s.CourierSession.AccessToken);
        var response=await client.GetFromJsonAsync<SettlementDetail>($"/api/v1/settlements/{id}?limit=1");Assert.Equal(id,response!.Settlement.Id);Assert.Single(response.Movements);
        client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.Customer.AccessToken);
        Assert.Equal(HttpStatusCode.Forbidden,(await client.GetAsync($"/api/v1/settlements/{id}")).StatusCode);
    }
}
