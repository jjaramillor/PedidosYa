using Delivery.Modules.Dispatch;
using Delivery.Modules.Deliveries;

namespace Delivery.Tests;
public sealed partial class MvpIntegrationTests
{
 [Fact]
 public async Task Old_availability_position_is_purged_without_removing_assignment_or_live_delivery_tracking()
 {
  var s=await PrepareDelivery("card");var dispatch=Service<DispatchService>();var deliveries=Service<DeliveryService>();
  await deliveries.UpdateLocationAsync(s.Courier,s.Order.Id,new(-12.041,-77.041),Ct);
  await dispatch.PurgeAvailabilityAsync(Ct);
  Assert.NotNull((await dispatch.ProfileAsync(s.Courier.Id,Ct))!.Location);
  fixture.Clock.Advance(TimeSpan.FromHours(25));
  await dispatch.PurgeAvailabilityAsync(Ct);await dispatch.PurgeAvailabilityAsync(Ct);
  var profile=await dispatch.ProfileAsync(s.Courier.Id,Ct);Assert.False(profile!.Available);
  Assert.Null(profile.Location);Assert.Null(profile.ZoneId);Assert.Null(profile.LocatedAt);
  Assert.Equal(s.Courier.Id,await dispatch.AssignedAsync(s.Order.Id,Ct));
  Assert.NotNull((await deliveries.GetAsync(CallerFor(s.Customer),s.Order.Id,Ct)).LastLocation);
 }
}
