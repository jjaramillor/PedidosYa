using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Delivery.Api;
using Delivery.BuildingBlocks;
using Delivery.Modules.Identity;
using Delivery.Modules.Payments;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Configuration;

namespace Delivery.Tests;
public sealed partial class MvpIntegrationTests
{
 [Fact]
 public async Task Operations_empty_queues_are_not_reported_as_backlog_and_threshold_is_bounded()
 {
  await fixture.ResetAsync();
  var config=new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string,string?>{["Messaging:RunWorker"]="true",["Operations:BacklogWarningSeconds"]="1"}).Build();
  var status=await OperationalStatus.ReadAsync(new(Guid.NewGuid(),true,"operations-test"),fixture.Source,Service<PaymentService>(),config,Ct);
  Assert.Empty(status.Attention);Assert.True(status.WorkerEnabled);Assert.Equal(30,status.BacklogWarningSeconds);
  Assert.Equal(0,status.Outbox.Pending);Assert.Equal(0,status.Outbox.OldestPendingSeconds);Assert.Equal(0,status.ManualPayments.Overdue);
 }
 [Fact]
 public async Task Operations_reports_blocked_work_without_exposing_payloads_or_granting_finance_access()
 {
  var s=await PrepareDelivery("cash");await Drain();
  using var scope=fixture.Factory.Services.CreateScope();var roles=scope.ServiceProvider.GetRequiredService<RoleService>();
  await roles.BootstrapAdminAsync("admin@mvp.test",Ct);var audit=await Register("operations-audit@mvp.test");await Drain();
  await roles.SaveAsync(s.Admin.Id,"ops-audit",new("Ops audit",["platform.audit.read"]),"operations-test",Ct);
  await roles.AssignAsync(s.Admin.Id,audit.User.Id,new(["customer","ops-audit"]),"operations-test",Ct);
  var baseline=await OutboxMonitor.ReadAsync(fixture.Source,Ct);
  await using(var seed=fixture.Source.CreateCommand("""
   INSERT INTO platform.outbox(id,type,payload,correlation_id,attempts,created_at,next_attempt_at,processed_at)
   VALUES(gen_random_uuid(),'private.test','{"secret":"DO_NOT_EXPOSE_PAYLOAD"}','private-correlation',0,now()-interval '10 minutes',now(),NULL),
   (gen_random_uuid(),'private.test','{}','private',3,now()-interval '5 minutes',now()+interval '1 hour',NULL),
   (gen_random_uuid(),'private.test','{}','private',10,now()-interval '20 minutes',now(),NULL),
   (gen_random_uuid(),'private.test','{}','private',10,now()-interval '1 day',now(),now());
   INSERT INTO payments.payments(id,order_id,customer_id,amount,currency,method,state,expires_at)
   VALUES(gen_random_uuid(),gen_random_uuid(),@customer,100,'PEN','yape','awaiting_verification',now()-interval '1 minute'),
   (gen_random_uuid(),gen_random_uuid(),@customer,100,'PEN','plin','refund_pending',now());
   """)){seed.Parameters.AddWithValue("customer",s.Customer.User.Id);await seed.ExecuteNonQueryAsync(Ct);}
  using var client=fixture.Factory.CreateClient();
  client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.Customer.AccessToken);
  Assert.Equal(HttpStatusCode.Forbidden,(await client.GetAsync("/api/v1/admin/operations/status")).StatusCode);
  client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",audit.AccessToken);
  using var response=await client.GetAsync("/api/v1/admin/operations/status");response.EnsureSuccessStatusCode();
  Assert.True(response.Headers.CacheControl?.NoStore);
  var json=await response.Content.ReadAsStringAsync();Assert.DoesNotContain("DO_NOT_EXPOSE_PAYLOAD",json);Assert.DoesNotContain("private-correlation",json);
  var status=await response.Content.ReadFromJsonAsync<OperationalSnapshot>();Assert.NotNull(status);
  Assert.False(status.WorkerEnabled);Assert.Equal(baseline.Pending+3,status.Outbox.Pending);Assert.Equal(baseline.Exhausted+1,status.Outbox.Exhausted);
  Assert.Equal(baseline.Retrying+1,status.Outbox.Retrying);Assert.True(status.Outbox.OldestPendingSeconds>=1200);
  Assert.Equal(1,status.ManualPayments.AwaitingVerification);Assert.Equal(1,status.ManualPayments.Overdue);Assert.Equal(1,status.ManualPayments.RefundPending);
  Assert.Contains("worker_disabled",status.Attention);Assert.Contains("outbox_exhausted",status.Attention);Assert.Contains("outbox_backlog",status.Attention);
  Assert.Contains("manual_expiry_overdue",status.Attention);Assert.Contains("manual_refund_pending",status.Attention);
  Assert.Equal(HttpStatusCode.Forbidden,(await client.GetAsync("/api/v1/admin/payments/manual/queue")).StatusCode);
 }
}
