using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Delivery.BuildingBlocks;
using Delivery.Contracts;
using Delivery.Modules.Configuration;
using Delivery.Modules.Deliveries;
using Delivery.Modules.Dispatch;
using Delivery.Modules.Identity;
using Delivery.Modules.Orders;
using Delivery.Modules.Payments;
using Delivery.Modules.Pricing;
using Microsoft.Extensions.DependencyInjection;

namespace Delivery.Tests;

public sealed partial class MvpIntegrationTests
{
    private async Task<Caller> AssignmentCourier(DeliveryScenario scenario,string email,string vehicle,Coordinate location)
    {
        var caller=CallerFor(await Register(email));var dispatch=Service<DispatchService>();
        await dispatch.ApplyAsync(caller,new(vehicle,[await Document(caller)]),Ct);
        await dispatch.DecideAsync(scenario.Admin,caller.Id,new("approved","assignment QA"),Ct);
        var zone=await Service<ConfigurationService>().LocateAsync(scenario.Quote.Branch.Location,Ct);
        await dispatch.AvailabilityAsync(caller,new(true,zone.ZoneId,location),Ct);return caller;
    }
    private async Task<OrderView> AssignmentOrder(DeliveryScenario scenario,int quantity=1)
    {
        var quote=await Service<PricingService>().QuoteAsync(scenario.Customer.User.Id,scenario.Quote.Address.Id,scenario.Order.BranchId,
            [new(scenario.Quote.Lines[0].ProductId,quantity,[])],null,0,Ct);
        var order=await Service<OrderService>().PlaceAsync(CallerFor(scenario.Customer),new(Guid.NewGuid(),quote.Id,"card",ModuleSql.Encode(new CardToken("sandbox-approved","visa",null))),Ct);
        await Drain();await Service<OrderService>().ActionAsync(scenario.Owner,order.Id,new(Guid.NewGuid(),"accepted","assignment QA"),Ct);await Drain();
        return await Service<OrderService>().GetAsync(order.Id,Ct);
    }

    [Fact]
    public async Task Assignment_policy_is_scoped_validated_audited_and_protected_by_HTTP_permissions()
    {
        var s=await PrepareDelivery("card",assign:false);var branch=s.Order.BranchId;
        var session=await Register("policy-admin@mvp.test");using var identityScope=fixture.Factory.Services.CreateScope();
        await identityScope.ServiceProvider.GetRequiredService<RoleService>().BootstrapAdminAsync(session.User.Email,Ct);
        using var admin=fixture.Factory.CreateClient();admin.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",session.AccessToken);
        using var customer=fixture.Factory.CreateClient();customer.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.Customer.AccessToken);
        var path=$"/api/v1/admin/branches/{branch}/dispatch-policy";
        var input=new SaveAssignmentPolicy(new([new("motorbike",2,25)],5),"vehicle policy QA");
        Assert.Equal(HttpStatusCode.Forbidden,(await customer.GetAsync("/api/v1/admin/dispatch/branches")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden,(await customer.GetAsync(path)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden,(await customer.PutAsJsonAsync(path,input)).StatusCode);
        Assert.Contains((await admin.GetFromJsonAsync<BranchReference[]>("/api/v1/admin/dispatch/branches"))!,item=>item.Id==branch);
        Assert.Equal(3,(await admin.GetFromJsonAsync<AssignmentPolicy>(path))!.Vehicles.Length);
        Assert.Equal(HttpStatusCode.NoContent,(await admin.PutAsJsonAsync(path,input)).StatusCode);
        var policy=(await admin.GetFromJsonAsync<AssignmentPolicy>(path))!;Assert.Equal(5,policy.MaximumPickupKilometers);Assert.Equal("motorbike",Assert.Single(policy.Vehicles).Vehicle);
        Assert.Equal(HttpStatusCode.BadRequest,(await admin.PutAsJsonAsync(path,input with {Policy=input.Policy with {Vehicles=[]}})).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest,(await admin.PutAsJsonAsync(path,input with {Reason=" "})).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound,(await admin.GetAsync($"/api/v1/admin/branches/{Guid.NewGuid()}/dispatch-policy")).StatusCode);
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM dispatch.branch_policies"));
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM platform.audit WHERE action='assignment-policy.saved' AND reason='vehicle policy QA'"));
    }

    [Fact]
    public async Task Assignment_uses_preparation_until_ready_then_prioritizes_distance()
    {
        var s=await PrepareDelivery("card",assign:false);var dispatch=Service<DispatchService>();
        var farther=await AssignmentCourier(s,"timed-arrival@mvp.test","bicycle",new(-12.08,-77.04));
        var accepted=(await Service<OrderService>().GetAsync(s.Order.Id,Ct)).AcceptedAt;Assert.NotNull(accepted);
        await dispatch.CancelAsync(s.Order.Id,Ct);await dispatch.OfferAsync(s.Order.Id,Ct);
        Assert.Equal(farther.Id,Assert.Single(await dispatch.OffersAsync(farther,Ct),o=>o.State=="pending").CourierId);
        await dispatch.CancelAsync(s.Order.Id,Ct);
        await Service<OrderService>().ActionAsync(s.Owner,s.Order.Id,new(Guid.NewGuid(),"preparing","QA"),Ct);
        await Service<OrderService>().ActionAsync(s.Owner,s.Order.Id,new(Guid.NewGuid(),"ready","QA"),Ct);await Drain();
        Assert.Equal(s.Courier.Id,Assert.Single(await dispatch.OffersAsync(s.Courier,Ct),o=>o.State=="pending").CourierId);
        Assert.Equal(accepted,(await Service<OrderService>().GetAsync(s.Order.Id,Ct)).AcceptedAt);
    }

    [Fact]
    public async Task Assignment_vehicle_and_unit_limits_also_block_manual_reassignment_and_late_acceptance()
    {
        var s=await PrepareDelivery("card",assign:false);var dispatch=Service<DispatchService>();
        await dispatch.CancelAsync(s.Order.Id,Ct);
        var bike=await AssignmentCourier(s,"motorbike@mvp.test","motorbike",new(-12.041,-77.04));
        var policy=new AssignmentPolicy([new("motorbike",1,20)],20);
        await dispatch.SavePolicyAsync(s.Admin,s.Order.BranchId,new(policy,"unit limit QA"),Ct);
        var order=await AssignmentOrder(s,2);
        Assert.DoesNotContain(await dispatch.OffersAsync(bike,Ct),o=>o.OrderId==order.Id);
        var blocked=await Assert.ThrowsAsync<ApiException>(()=>dispatch.ReassignAsync(s.Admin,order.Id,bike.Id,"over capacity QA",Service<DeliveryService>(),Ct));
        Assert.Equal("courier_ineligible",blocked.Code);
        policy=policy with {Vehicles=[new("motorbike",2,20)]};
        await dispatch.SavePolicyAsync(s.Admin,s.Order.BranchId,new(policy,"two units QA"),Ct);await dispatch.OfferAsync(order.Id,Ct);
        var offer=Assert.Single(await dispatch.OffersAsync(bike,Ct),o=>o.State=="pending");
        var wrongVehicle=await Assert.ThrowsAsync<ApiException>(()=>dispatch.ReassignAsync(s.Admin,order.Id,s.Courier.Id,"wrong vehicle QA",Service<DeliveryService>(),Ct));
        Assert.Equal("courier_ineligible",wrongVehicle.Code);
        await dispatch.SavePolicyAsync(s.Admin,s.Order.BranchId,new(policy with {Vehicles=[new("motorbike",1,20)]},"limit changed QA"),Ct);
        Assert.Equal("courier_ineligible",(await Assert.ThrowsAsync<ApiException>(()=>dispatch.DecideOfferAsync(bike,offer.Id,true,Ct))).Code);
        Assert.Null(await dispatch.AssignedAsync(order.Id,Ct));
        // A courier may reject an offer even after its requirements change.
        await dispatch.DecideOfferAsync(bike,offer.Id,false,Ct);
    }

    [Theory]
    [InlineData("unavailable")]
    [InlineData("stale")]
    [InlineData("vehicle")]
    public async Task Assignment_rechecks_eligibility_when_accepting_an_existing_offer(string changed)
    {
        var s=await PrepareDelivery("card",assign:false);var dispatch=Service<DispatchService>();var offer=Assert.Single(await dispatch.OffersAsync(s.Courier,Ct));
        if(changed=="vehicle")await dispatch.SavePolicyAsync(s.Admin,s.Order.BranchId,new(new([new("car",null,20)],20),"vehicle changed QA"),Ct);
        else
        {
            await using var change=fixture.Source.CreateCommand(changed=="stale"?"UPDATE dispatch.couriers SET located_at=now()-interval '3 minutes' WHERE id=@id":"UPDATE dispatch.couriers SET available=false WHERE id=@id");
            change.Parameters.AddWithValue("id",s.Courier.Id);await change.ExecuteNonQueryAsync();
        }
        var denied=await Assert.ThrowsAsync<ApiException>(()=>dispatch.DecideOfferAsync(s.Courier,offer.Id,true,Ct));
        Assert.Equal("courier_ineligible",denied.Code);Assert.Null(await dispatch.AssignedAsync(s.Order.Id,Ct));
        Assert.Equal(0,await fixture.CountAsync("SELECT count(*) FROM platform.outbox WHERE type='dispatch.assigned.v1'"));
    }

    [Fact]
    public async Task Assignment_pending_reservation_is_exclusive_during_concurrent_offers_and_acceptance()
    {
        var s=await PrepareDelivery("card",assign:false);var dispatch=Service<DispatchService>();
        var second=await AssignmentOrder(s);await dispatch.CancelAsync(s.Order.Id,Ct);
        await Task.WhenAll(Enumerable.Range(0,6).Select(i=>dispatch.OfferAsync(i%2==0?s.Order.Id:second.Id,Ct)));
        var pending=Assert.Single(await dispatch.OffersAsync(s.Courier,Ct),o=>o.State=="pending");
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM dispatch.offers WHERE state='pending'"));
        await Task.WhenAll(dispatch.DecideOfferAsync(s.Courier,pending.Id,true,Ct),dispatch.DecideOfferAsync(s.Courier,pending.Id,true,Ct));
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM dispatch.offers WHERE state='accepted'"));
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM platform.outbox WHERE type='dispatch.assigned.v1'"));
        var other=pending.OrderId==s.Order.Id?second.Id:s.Order.Id;
        Assert.Equal("courier_ineligible",(await Assert.ThrowsAsync<ApiException>(()=>dispatch.ReassignAsync(s.Admin,other,s.Courier.Id,"busy QA",Service<DeliveryService>(),Ct))).Code);
    }

    [Fact]
    public async Task Assignment_expired_reservation_releases_capacity_and_uses_courier_offer_window()
    {
        var s=await PrepareDelivery("card",assign:false);var dispatch=Service<DispatchService>();var old=Assert.Single(await dispatch.OffersAsync(s.Courier,Ct));
        await using(var expire=fixture.Source.CreateCommand("UPDATE dispatch.offers SET expires_at=now()-interval '1 second' WHERE id=@id"))
        {expire.Parameters.AddWithValue("id",old.Id);await expire.ExecuteNonQueryAsync();}
        await dispatch.SavePolicyAsync(s.Admin,s.Order.BranchId,new(AssignmentPolicy.Default with {OfferSeconds=90},"offer window QA"),Ct);
        var second=await AssignmentOrder(s);var next=Assert.Single(await dispatch.OffersAsync(s.Courier,Ct),o=>o.State=="pending"&&o.OrderId==second.Id);
        Assert.InRange((next.ExpiresAt-DateTimeOffset.UtcNow).TotalSeconds,75,91); // Courier policy 90 seconds; merchant acceptance stays 120.
        Assert.Equal("offer_expired",(await Assert.ThrowsAsync<ApiException>(()=>dispatch.DecideOfferAsync(s.Courier,old.Id,true,Ct))).Code);
        await dispatch.DecideOfferAsync(s.Courier,next.Id,false,Ct);await dispatch.OfferAsync(second.Id,Ct);
        Assert.Single(await dispatch.OffersAsync(s.Courier,Ct),o=>o.OrderId==second.Id);
        Assert.Null(await dispatch.AssignedAsync(second.Id,Ct));
    }

    [Fact]
    public async Task Assignment_manual_reassignment_obeys_pickup_radius_and_is_idempotent_for_current_courier()
    {
        var s=await PrepareDelivery("card",assign:false);var dispatch=Service<DispatchService>();
        var far=await AssignmentCourier(s,"radius@mvp.test","bicycle",new(-12.08,-77.04));
        await dispatch.SavePolicyAsync(s.Admin,s.Order.BranchId,new(AssignmentPolicy.Default with {MaximumPickupKilometers=.1},"radius QA"),Ct);
        Assert.Equal("courier_ineligible",(await Assert.ThrowsAsync<ApiException>(()=>dispatch.ReassignAsync(s.Admin,s.Order.Id,far.Id,"outside radius QA",Service<DeliveryService>(),Ct))).Code);
        await dispatch.ReassignAsync(s.Admin,s.Order.Id,s.Courier.Id,"same pending courier QA",Service<DeliveryService>(),Ct);
        var zone=await Service<ConfigurationService>().LocateAsync(s.Quote.Branch.Location,Ct);
        await dispatch.AvailabilityAsync(s.Courier,new(false,zone.ZoneId,s.Quote.Branch.Location),Ct);
        await dispatch.ReassignAsync(s.Admin,s.Order.Id,s.Courier.Id,"repeat QA",Service<DeliveryService>(),Ct);
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM platform.audit WHERE action='courier.reassigned'"));
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM platform.outbox WHERE type='dispatch.assigned.v1'"));
    }
}
