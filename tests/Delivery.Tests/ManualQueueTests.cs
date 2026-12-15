using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Delivery.BuildingBlocks;
using Delivery.Modules.Payments;
using Delivery.Modules.Identity;
using Microsoft.Extensions.DependencyInjection;

namespace Delivery.Tests;
public sealed partial class MvpIntegrationTests
{
 [Fact]
 public async Task Manual_queue_pages_beyond_200_and_filters_reports_without_verifying_them()
 {
  var (s,_)=await PendingWallet("yape");var payments=Service<PaymentService>();
  await payments.ReportManualAsync(CallerFor(s.Customer),s.Order.Id,"UNVERIFIED",Ct);
  // Synthetic queue volume belongs only to this isolated test database.
  await using(var insert=fixture.Source.CreateCommand("""
   INSERT INTO payments.payments(id,order_id,customer_id,amount,currency,method,state,manual_details,expires_at,created_at)
   SELECT gen_random_uuid(),gen_random_uuid(),customer_id,amount,currency,'plin','awaiting_verification',manual_details,
   clock_timestamp()+make_interval(mins=>n),clock_timestamp()+make_interval(secs=>n)
   FROM payments.payments CROSS JOIN generate_series(1,205) n WHERE order_id=@order
   """)){insert.Parameters.AddWithValue("order",s.Order.Id);await insert.ExecuteNonQueryAsync(Ct);}
  var first=await payments.SearchManualQueueAsync(s.Admin,"","",false,1,100,Ct);
  var second=await payments.SearchManualQueueAsync(s.Admin,"","",false,2,100,Ct);
  var last=await payments.SearchManualQueueAsync(s.Admin,"","",false,3,100,Ct);
  Assert.Equal(206,first.Total);Assert.Equal(100,first.Rows.Length);Assert.Equal(100,second.Rows.Length);Assert.Equal(6,last.Rows.Length);
  Assert.Equal(206,first.Rows.Concat(second.Rows).Concat(last.Rows).Select(row=>row.OrderId).Distinct().Count());
  Assert.True(first.Rows.Zip(first.Rows.Skip(1)).All(pair=>pair.First.ExpiresAt<=pair.Second.ExpiresAt));
  var reported=await payments.SearchManualQueueAsync(s.Admin,"awaiting_verification","yape",true,1,50,Ct);
  Assert.Equal(s.Order.Id,Assert.Single(reported.Rows).OrderId);Assert.Equal("UNVERIFIED",reported.Rows[0].CustomerReference);
  Assert.Equal(0,(await payments.InfoAsync(s.Order.Id,Ct)).Captured);
  Assert.Empty((await payments.SearchManualQueueAsync(s.Admin,"","plin",true,1,50,Ct)).Rows);
  await using(var update=fixture.Source.CreateCommand("UPDATE payments.payments SET state='refund_pending' WHERE order_id=@order")){update.Parameters.AddWithValue("order",s.Order.Id);await update.ExecuteNonQueryAsync(Ct);}
  Assert.Equal(s.Order.Id,(await payments.SearchManualQueueAsync(s.Admin,"","",false,1,50,Ct)).Rows[0].OrderId);
 }
 [Fact]
 public async Task Manual_queue_requires_finance_permission_and_rejects_invalid_queries()
 {
  var (s,_)=await PendingWallet("plin");
  using var client=fixture.Factory.CreateClient();
  client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.Customer.AccessToken);
  Assert.Equal(HttpStatusCode.Forbidden,(await client.GetAsync("/api/v1/admin/payments/manual/queue")).StatusCode);
  // Service authorization also runs before accepting filter input.
  var payments=Service<PaymentService>();
  await Assert.ThrowsAsync<ApiException>(()=>payments.SearchManualQueueAsync(CallerFor(s.Customer),"","",false,1,50,Ct));
  foreach(var args in new[]{("unknown","",1,50),("","card",1,50),("","",0,50),("","",1,101)})
   await Assert.ThrowsAsync<ApiException>(()=>payments.SearchManualQueueAsync(s.Admin,args.Item1,args.Item2,false,args.Item3,args.Item4,Ct));
  Assert.Empty((await payments.SearchManualQueueAsync(s.Admin,"captured","plin",false,1,50,Ct)).Rows);
  using var scope=fixture.Factory.Services.CreateScope();
  var roles=scope.ServiceProvider.GetRequiredService<RoleService>();await roles.BootstrapAdminAsync("admin@mvp.test",Ct);
  var finance=await Register("queue-finance@mvp.test");
  await roles.SaveAsync(s.Admin.Id,"queue-finance",new("Queue finance",["finance.manage"]),"queue-test",Ct);
  await roles.AssignAsync(s.Admin.Id,finance.User.Id,new(["customer","queue-finance"]),"queue-test",Ct);
  client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",finance.AccessToken);
  var response=await client.GetFromJsonAsync<ManualQueuePage>("/api/v1/admin/payments/manual/queue?method=plin&pageSize=1");
  Assert.NotNull(response);Assert.Equal(s.Order.Id,Assert.Single(response.Rows).OrderId);
  Assert.Equal(HttpStatusCode.BadRequest,(await client.GetAsync("/api/v1/admin/payments/manual/queue?pageSize=101")).StatusCode);
  Assert.Equal(HttpStatusCode.Forbidden,(await client.GetAsync($"/api/v1/orders/{s.Order.Id}")).StatusCode);
 }
}
