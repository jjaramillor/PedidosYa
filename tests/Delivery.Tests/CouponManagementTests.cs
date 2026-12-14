using System.Net;
using System.Net.Http.Headers;
using Delivery.BuildingBlocks;
using Delivery.Modules.Pricing;
using Delivery.Modules.Orders;

namespace Delivery.Tests;
public sealed partial class MvpIntegrationTests
{
    [Fact]
    public async Task Coupon_management_preserves_uses_identity_and_confirmed_order_discounts()
    {
        var s=await PrepareDelivery("card",merchantFundsDiscount:true);var pricing=Service<PricingService>();
        var item=Assert.Single(await pricing.CouponsAsync(s.Admin,"financeqa",true,Ct));
        Assert.Equal(1,item.Used);Assert.Equal(0,item.Released);Assert.Equal(9,item.Remaining);
        var input=new CouponInput(item.Code,item.BranchId,item.StartsAt,item.EndsAt,0,2500,1500,20,2,false,true,"Update future promotion");
        await pricing.SaveCouponAsync(s.Admin,item.Id,input,Ct);
        var updated=Assert.Single(await pricing.CouponsAsync(s.Admin,"financeqa",null,Ct));
        Assert.Equal(1,updated.Used);Assert.Equal(19,updated.Remaining);Assert.Equal(2500,updated.DiscountBasisPoints);
        Assert.Equal(s.Quote.Discount,(await Service<OrderService>().GetAsync(s.Order.Id,Ct)).Quote.Discount);
        await Assert.ThrowsAsync<ApiException>(()=>pricing.SaveCouponAsync(s.Admin,item.Id,input with {Code="CHANGED"},Ct));
        await Assert.ThrowsAsync<ApiException>(()=>pricing.SaveCouponAsync(s.Admin,item.Id,input with {BranchId=null},Ct));
        await Assert.ThrowsAsync<ApiException>(()=>pricing.SaveCouponAsync(s.Admin,Guid.NewGuid(),input,Ct));
        await pricing.ReleaseCouponAsync(s.Order.Id,Ct);
        var released=Assert.Single(await pricing.CouponsAsync(s.Admin,"financeqa",null,Ct));
        Assert.Equal(0,released.Used);Assert.Equal(1,released.Released);Assert.Equal(20,released.Remaining);
        using var client=fixture.Factory.CreateClient();
        client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.Customer.AccessToken);
        Assert.Equal(HttpStatusCode.Forbidden,(await client.GetAsync("/api/v1/admin/coupons")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden,(await client.GetAsync("/api/v1/admin/coupons/branches")).StatusCode);
    }
    [Fact]
    public async Task Coupon_pause_is_partial_idempotent_and_blocks_new_quotes_until_reactivated()
    {
        var s=await PrepareDelivery("card",merchantFundsDiscount:true);var pricing=Service<PricingService>();
        var item=Assert.Single(await pricing.CouponsAsync(s.Admin,null,null,Ct));
        for(var i=0;i<2;i++)await pricing.ActivateCouponAsync(s.Admin,item.Id,new(false,"Pause campaign"),Ct);
        Assert.Empty(await pricing.CouponsAsync(s.Admin,null,true,Ct));
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM platform.audit WHERE action='coupon.activation-changed'"));
        var lines=s.Quote.Lines.Select(l=>new Delivery.Contracts.BasketLine(l.ProductId,l.Quantity,l.Modifiers.Select(m=>m.Id).ToArray())).ToArray();
        await Assert.ThrowsAsync<ApiException>(()=>pricing.QuoteAsync(s.Customer.User.Id,s.Quote.Address.Id,s.Order.BranchId,lines,item.Code,0,Ct));
        await pricing.ActivateCouponAsync(s.Admin,item.Id,new(true,"Resume campaign"),Ct);
        Assert.True((await pricing.QuoteAsync(s.Customer.User.Id,s.Quote.Address.Id,s.Order.BranchId,lines,item.Code,0,Ct)).Discount>0);
        await Assert.ThrowsAsync<ApiException>(()=>pricing.ActivateCouponAsync(CallerFor(s.Customer),item.Id,new(false,"No permission"),Ct));
        await Assert.ThrowsAsync<ApiException>(()=>pricing.ActivateCouponAsync(s.Admin,Guid.NewGuid(),new(false,"Missing"),Ct));
    }
}
