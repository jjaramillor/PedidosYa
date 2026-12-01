using Delivery.BuildingBlocks;
using Delivery.Contracts;
using Delivery.Modules.Dispatch;

namespace Delivery.Tests;

public sealed class AssignmentPolicyTests
{
    private static readonly DateTimeOffset Now=new(2026,12,1,12,0,0,TimeSpan.Zero);
    private static OrderView Order(string state="accepted")
    {
        var branch=new BranchSnapshot(Guid.NewGuid(),Guid.NewGuid(),"QA",new(0,0),"PEN",0,true,20);
        var quote=new QuoteSnapshot(Guid.NewGuid(),Guid.NewGuid(),branch,new(Guid.NewGuid(),"QA","QA","",new(0,.02)),
            [new(Guid.NewGuid(),"QA",2,100,[]),new(Guid.NewGuid(),"QA2",1,100,[])],"PEN",300,0,0,0,0,0,300,0,0,null,Now.AddMinutes(5));
        return new(Guid.NewGuid(),quote.CustomerId,branch.Id,state,quote,Now.AddHours(-1)){AcceptedAt=Now};
    }

    [Fact]
    public void Preparation_changes_ranking_without_preferring_a_later_pickup()
    {
        var policy=AssignmentPolicy.Default;
        var near=new CourierCandidate(Guid.NewGuid(),new(0,.01),"bicycle",1);
        var timed=new CourierCandidate(Guid.NewGuid(),new(0,.04),"bicycle",1);
        var late=new CourierCandidate(Guid.NewGuid(),new(0,.12),"bicycle",1);
        var order=Order();
        Assert.Equal(new[]{timed.Id,near.Id,late.Id},policy.Rank([late,near,timed],order,Now).Select(score=>score.CourierId));
        Assert.Equal(near.Id,policy.Rank([timed,near],order with {State="ready"},Now)[0].CourierId);
        Assert.Equal(near.Id,policy.Rank([timed,near],order,Now.AddMinutes(21))[0].CourierId);
        Assert.Equal(timed.Id,policy.Rank([near,timed],order with {AcceptedAt=null},Now)[0].CourierId);
    }

    [Fact]
    public void Vehicle_unit_limits_and_available_capacity_are_hard_filters()
    {
        var order=Order();var courier=new CourierCandidate(Guid.NewGuid(),new(0,.01),"motorbike",1);
        var policy=new AssignmentPolicy([new("motorbike",2,20)],20);
        Assert.Null(policy.Evaluate(courier,order,Now)); // Sum quantities across lines, not the line count.
        policy=policy with {Vehicles=[new("motorbike",3,20)]};
        Assert.NotNull(policy.Evaluate(courier,order,Now));
        Assert.Null(policy.Evaluate(courier with {Vehicle="car"},order,Now));
        Assert.Null(policy.Evaluate(courier with {Capacity=0},order,Now));
        var distance=Geo.Kilometers(courier.Location,order.Quote.Branch.Location);
        Assert.NotNull((policy with {MaximumPickupKilometers=distance}).Evaluate(courier,order,Now));
        Assert.Null((policy with {MaximumPickupKilometers=distance-.000001}).Evaluate(courier,order,Now));
    }

    [Fact]
    public void Equal_scores_have_stable_order_regardless_of_enumeration()
    {
        var a=new CourierCandidate(Guid.Parse("00000000-0000-0000-0000-000000000001"),new(0,.01),"car",1);
        var b=a with {Id=Guid.Parse("00000000-0000-0000-0000-000000000002")};
        Assert.Equal(new[]{a.Id,b.Id},AssignmentPolicy.Default.Rank([b,a],Order(),Now).Select(score=>score.CourierId));
    }

    [Theory]
    [InlineData("truck",null,20,20)]
    [InlineData("car",0,20,20)]
    [InlineData("car",1,0,20)]
    [InlineData("car",1,131,20)]
    [InlineData("car",1,double.NaN,20)]
    [InlineData("car",1,20,0)]
    [InlineData("car",1,20,101)]
    public void Invalid_policy_is_rejected(string vehicle,int? units,double speed,double radius)
        =>Assert.Throws<ApiException>(()=>new AssignmentPolicy([new(vehicle,units,speed)],radius).Validate());

    [Fact]
    public void Duplicate_or_missing_vehicle_rules_are_rejected()
    {
        Assert.Throws<ApiException>(()=>new AssignmentPolicy([],20).Validate());
        Assert.Throws<ApiException>(()=>new AssignmentPolicy(null!,20).Validate());
        Assert.Throws<ApiException>(()=>new AssignmentPolicy([new("car",null,20),new("car",5,25)],20).Validate());
        Assert.Throws<ApiException>(()=>(AssignmentPolicy.Default with {OfferSeconds=29}).Validate());
        Assert.Throws<ApiException>(()=>(AssignmentPolicy.Default with {OfferSeconds=3601}).Validate());
        AssignmentPolicy.Default.Validate();
    }
}
