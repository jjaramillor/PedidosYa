using System.Net;
using System.Net.Http.Headers;
using Delivery.BuildingBlocks;
using Delivery.Modules.Deliveries;
using Delivery.Modules.Orders;
using Delivery.Modules.Payments;
using Microsoft.AspNetCore.Http;

namespace Delivery.Tests;

public sealed partial class MvpIntegrationTests
{
    private async Task<Guid> DeliveryPhoto(Caller owner)
    {
        var bytes=Convert.FromBase64String("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aXioAAAAASUVORK5CYII=");
        using var stream=new MemoryStream(bytes);
        var file=new FormFile(stream,0,stream.Length,"file","entrega-ficticia.png"){Headers=new HeaderDictionary(),ContentType="image/png"};
        return (await Service<PrivateDocumentStore>().UploadAsync(owner,file,Ct)).Id;
    }

    [Theory]
    [InlineData("card")]
    [InlineData("cash")]
    public async Task Photographic_delivery_after_PIN_lock_is_owned_private_and_idempotent(string method)
    {
        var s=await PrepareDelivery(method);await StartRoute(s);var delivery=Service<DeliveryService>();
        var correct=(await delivery.GetAsync(CallerFor(s.Customer),s.Order.Id,Ct)).DeliveryPin;
        var wrong=correct=="000000"?"111111":"000000";
        for(var i=0;i<5;i++)Assert.Equal(422,(await Assert.ThrowsAsync<ApiException>(()=>delivery.ActionAsync(s.Courier,s.Order.Id,new(Guid.NewGuid(),"delivered",wrong,null,"wrong PIN QA",true),Ct))).StatusCode);
        Assert.Equal(422,(await Assert.ThrowsAsync<ApiException>(()=>delivery.ActionAsync(s.Courier,s.Order.Id,new(Guid.NewGuid(),"delivered",correct,null,"correct after lock QA",true),Ct))).StatusCode);
        var foreign=await DeliveryPhoto(CallerFor(s.Customer));var pdf=Guid.Parse(await Document(s.Courier));
        foreach(var invalid in new[]{foreign,pdf})
            Assert.Equal(422,(await Assert.ThrowsAsync<ApiException>(()=>delivery.ActionAsync(s.Courier,s.Order.Id,new(Guid.NewGuid(),"delivered",null,invalid,"invalid evidence QA",true),Ct))).StatusCode);
        Assert.Equal("in_transit",(await delivery.GetAsync(s.Courier,s.Order.Id,Ct)).State);
        Assert.Equal(5,await fixture.CountAsync("SELECT drop_attempts FROM deliveries.deliveries"));
        var photo=await DeliveryPhoto(s.Courier);
        if(method=="cash")Assert.Equal("cash_not_collected",(await Assert.ThrowsAsync<ApiException>(()=>delivery.ActionAsync(s.Courier,s.Order.Id,new(Guid.NewGuid(),"delivered",null,photo,"cash pending QA"),Ct))).Code);
        var request=new DeliveryAction(Guid.NewGuid(),"delivered",null,photo,"photo QA",true);
        await delivery.ActionAsync(s.Courier,s.Order.Id,request,Ct);await delivery.ActionAsync(s.Courier,s.Order.Id,request,Ct);await Drain();
        var result=await delivery.GetAsync(CallerFor(s.Customer),s.Order.Id,Ct);
        Assert.Equal("delivered",result.State);Assert.Equal(photo,result.EvidenceId);Assert.Null(result.DeliveryPin);Assert.Null(result.PickupPin);
        Assert.Equal("closed",(await Service<OrderService>().GetAsync(s.Order.Id,Ct)).State);
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM platform.audit WHERE action='delivery.delivered'"));
        Assert.Equal(0,await fixture.CountAsync("SELECT count(*) FROM (SELECT voucher_id FROM ledger.lines GROUP BY voucher_id HAVING sum(amount)<>0) imbalance"));
        if(method=="card")Assert.Equal(s.Quote.Total,(await Service<PaymentService>().InfoAsync(s.Order.Id,Ct)).Captured);
        using var customer=fixture.Factory.CreateClient();customer.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.Customer.AccessToken);
        Assert.Equal(HttpStatusCode.OK,(await customer.GetAsync("/api/v1/documents/"+photo)).StatusCode);
        var outsider=await Register("photo-outsider@mvp.test");using var stranger=fixture.Factory.CreateClient();stranger.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",outsider.AccessToken);
        Assert.Equal(HttpStatusCode.NotFound,(await stranger.GetAsync("/api/v1/documents/"+photo)).StatusCode);
        Assert.Equal(404,(await Assert.ThrowsAsync<ApiException>(()=>Service<PrivateDocumentStore>().GetAsync(s.Owner,photo,Ct))).StatusCode);
    }
}
