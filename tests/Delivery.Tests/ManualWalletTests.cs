using System.Net;
using System.Net.Http.Headers;
using Delivery.BuildingBlocks;
using Delivery.Contracts;
using Delivery.Modules.Deliveries;
using Delivery.Modules.Dispatch;
using Delivery.Modules.Ledger;
using Delivery.Modules.Orders;
using Delivery.Modules.Payments;
using Delivery.Modules.Pricing;

namespace Delivery.Tests;
public sealed partial class MvpIntegrationTests
{
 [Fact]
 public async Task Manual_only_mode_disables_card_and_leaves_incomplete_wallets_disabled()
 {
  await fixture.ResetAsync();
  var payments=new PaymentService(fixture.Source,Service<IPaymentGateway>(),Service<IIdentityDirectory>(),Service<ICoverageDirectory>(),Microsoft.Extensions.Options.Options.Create(new PaymentOptions{Provider="manual"}));
  Assert.False(await payments.MethodEnabledAsync("card",Ct));Assert.True(await payments.MethodEnabledAsync("cash",Ct));
  Assert.False(await payments.MethodEnabledAsync("yape",Ct));Assert.False(await payments.MethodEnabledAsync("plin",Ct));
  await Assert.ThrowsAsync<ApiException>(()=>payments.CreateAsync(Guid.NewGuid(),Guid.NewGuid(),1000,"PEN","card",null,Ct));
 }
 private async Task<(DeliveryScenario Scenario,CheckoutInput Input)> PendingWallet(string method)
 {
  var s=await PrepareDelivery("card",assign:false);var orders=Service<OrderService>();
  await orders.ActionAsync(s.Owner,s.Order.Id,new(Guid.NewGuid(),"cancelled","Free baseline fixture"),Ct);await Drain();
  await Service<PaymentService>().SaveWalletAsync(s.Admin,method,new(true,"Plataforma QA","999-111-222","https://example.test/qr.png",15,"Test verified destination"),Ct);
  var quote=await LaunchQuote(s);var input=new CheckoutInput(Guid.NewGuid(),quote.Id,method,null);
  var order=await orders.PlaceAsync(CallerFor(s.Customer),input,Ct);await Drain();
  return (s with{Order=order,Quote=quote},input);
 }
 [Theory]
 [InlineData("yape")]
 [InlineData("plin")]
 public async Task Manual_wallet_report_does_not_confirm_and_operator_receipt_is_idempotent_through_delivery(string method)
 {
  var (s,input)=await PendingWallet(method);var payments=Service<PaymentService>();var orders=Service<OrderService>();
  Assert.Equal("payment_pending",(await orders.GetAsync(s.Order.Id,Ct)).State);
  Assert.Equal("awaiting_verification",(await payments.InfoAsync(s.Order.Id,Ct)).State);
  Assert.Equal(s.Order.Id,(await orders.PlaceAsync(CallerFor(s.Customer),input,Ct)).Id);
  await payments.ReportManualAsync(CallerFor(s.Customer),s.Order.Id,"CLIENT-1",Ct);await payments.ReportManualAsync(CallerFor(s.Customer),s.Order.Id,"CLIENT-1",Ct);
  Assert.Equal(0,(await payments.InfoAsync(s.Order.Id,Ct)).Captured);
  await Assert.ThrowsAsync<ApiException>(()=>payments.ReviewManualAsync(CallerFor(s.Customer),s.Order.Id,new(true,s.Quote.Total,"BANK-1","Unauthorized"),orders,Ct));
  await Assert.ThrowsAsync<ApiException>(()=>payments.ReviewManualAsync(s.Admin,s.Order.Id,new(true,s.Quote.Total-1,"BANK-1","Wrong amount"),orders,Ct));
  await Task.WhenAll(Enumerable.Range(0,3).Select(_=>payments.ReviewManualAsync(s.Admin,s.Order.Id,new(true,s.Quote.Total,"BANK-1","Abono comprobado"),orders,Ct)));
  await Drain();Assert.Equal("confirmed",(await orders.GetAsync(s.Order.Id,Ct)).State);
  Assert.Equal(s.Quote.Total,(await payments.InfoAsync(s.Order.Id,Ct)).Captured);
  Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM payments.manual_receipts"));
  await orders.ActionAsync(s.Owner,s.Order.Id,new(Guid.NewGuid(),"accepted","Accept verified payment"),Ct);await Drain();
  var offer=Assert.Single(await Service<DispatchService>().OffersAsync(s.Courier,Ct),o=>o.OrderId==s.Order.Id&&o.State=="pending");
  await Service<DispatchService>().DecideOfferAsync(s.Courier,offer.Id,true,Ct);await Drain();
  await orders.ActionAsync(s.Owner,s.Order.Id,new(Guid.NewGuid(),"preparing","Prepare"),Ct);
  await orders.ActionAsync(s.Owner,s.Order.Id,new(Guid.NewGuid(),"ready","Ready"),Ct);await Drain();
  await Service<DeliveryService>().ActionAsync(s.Courier,s.Order.Id,new(Guid.NewGuid(),"arrived",null,null,"Arrived"),Ct);
  await StartRoute(s);
  var pin=(await Service<DeliveryService>().GetAsync(CallerFor(s.Customer),s.Order.Id,Ct)).DeliveryPin;
  await Service<DeliveryService>().ActionAsync(s.Courier,s.Order.Id,new(Guid.NewGuid(),"delivered",pin,null,"Delivered"),Ct);await Drain();
  Assert.Equal("closed",(await orders.GetAsync(s.Order.Id,Ct)).State);
  Assert.Equal(s.Quote.Total,(await payments.InfoAsync(s.Order.Id,Ct)).Captured);
  Assert.Equal(0,await fixture.CountAsync("SELECT COALESCE(sum(amount),0)::bigint FROM ledger.lines"));
 }
 [Fact]
 public async Task Manual_wallet_configuration_is_disabled_until_complete_and_snapshots_are_immutable()
 {
  var (s,_)=await PendingWallet("yape");var payments=Service<PaymentService>();
  var original=await payments.ManualInfoAsync(s.Order.Id,Ct);
  await payments.SaveWalletAsync(s.Admin,"yape",new(false,"Otro titular","888","https://example.test/new.png",20,"Change future settings"),Ct);
  Assert.Equal(original.Destination,(await payments.ManualInfoAsync(s.Order.Id,Ct)).Destination);
  await Assert.ThrowsAsync<ApiException>(()=>payments.SaveWalletAsync(s.Admin,"plin",new(true,"","","",15,"Incomplete"),Ct));
  await Assert.ThrowsAsync<ApiException>(()=>payments.SaveWalletAsync(CallerFor(s.Customer),"plin",new(false,"","","",15,"Unauthorized"),Ct));
  await Assert.ThrowsAsync<ApiException>(()=>payments.ReportManualAsync(s.Courier,s.Order.Id,"NOT-OWNER",Ct));
  using var client=fixture.Factory.CreateClient();client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.CourierSession.AccessToken);
  Assert.Equal(HttpStatusCode.Forbidden,(await client.GetAsync($"/api/v1/orders/{s.Order.Id}/manual-payment")).StatusCode);
 }
 [Fact]
 public async Task Expired_manual_purchase_releases_stock_and_late_receipt_requires_real_refund_without_reopening()
 {
  var (s,_)=await PendingWallet("plin");var payments=Service<PaymentService>();var orders=Service<OrderService>();
  await using(var query=fixture.Source.CreateCommand("UPDATE payments.payments SET expires_at=clock_timestamp()-interval '1 second' WHERE order_id=@id")){query.Parameters.AddWithValue("id",s.Order.Id);await query.ExecuteNonQueryAsync(Ct);}
  await payments.ExpireManualAsync(Ct);await payments.ExpireManualAsync(Ct);await Drain();
  Assert.Equal("cancelled",(await orders.GetAsync(s.Order.Id,Ct)).State);
  await payments.ReviewManualAsync(s.Admin,s.Order.Id,new(true,s.Quote.Total,"LATE-1","Abono tardío real"),orders,Ct);await Drain();
  Assert.Equal("cancelled",(await orders.GetAsync(s.Order.Id,Ct)).State);
  var info=await payments.InfoAsync(s.Order.Id,Ct);Assert.Equal("refund_pending",info.State);Assert.Equal(0,info.Refunded);
  await Assert.ThrowsAsync<ApiException>(()=>payments.RefundAsync(s.Admin,s.Order.Id,new(Guid.NewGuid(),s.Quote.Total,"Wrong automatic route"),Ct));
  var refund=new ManualRefund(Guid.NewGuid(),s.Quote.Total,"REFUND-REAL-1","Transferencia devuelta comprobada");
  await payments.RefundManualAsync(s.Admin,s.Order.Id,refund,orders,Ct);await payments.RefundManualAsync(s.Admin,s.Order.Id,refund,orders,Ct);await Drain();
  Assert.Equal(s.Quote.Total,(await payments.InfoAsync(s.Order.Id,Ct)).Refunded);
  Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM payments.refunds WHERE external_reference IS NOT NULL"));
  Assert.Equal(0,await fixture.CountAsync("SELECT COALESCE(sum(amount),0)::bigint FROM ledger.lines"));
 }
 [Fact]
 public async Task Manual_receipt_reference_cannot_be_reused_and_pending_checkout_is_recoverable_with_cart()
 {
  var (s,input)=await PendingWallet("yape");var payments=Service<PaymentService>();var pricing=Service<PricingService>();var orders=Service<OrderService>();
  var lines=s.Quote.Lines.Select(l=>new Delivery.Contracts.BasketLine(l.ProductId,l.Quantity,l.Modifiers.Select(m=>m.Id).ToArray())).ToArray();
  await pricing.SaveCartAsync(s.Customer.User.Id,new(s.Order.BranchId,lines),Ct);
  Assert.Equal(s.Order.Id,(await orders.PlaceAsync(CallerFor(s.Customer),input,Ct)).Id);
  await Assert.ThrowsAsync<ApiException>(()=>orders.PlaceAsync(CallerFor(s.Customer),input with{OperationId=Guid.NewGuid()},Ct));
  Assert.NotNull(await pricing.CartAsync(s.Customer.User.Id,Ct));
  await payments.ReviewManualAsync(s.Admin,s.Order.Id,new(true,s.Quote.Total,"UNIQUE-1","Verified"),orders,Ct);await Drain();
  await orders.ActionAsync(s.Owner,s.Order.Id,new(Guid.NewGuid(),"cancelled","Cancel received payment"),Ct);await Drain();
  Assert.Equal("refund_pending",(await payments.InfoAsync(s.Order.Id,Ct)).State);Assert.Equal(0,(await payments.InfoAsync(s.Order.Id,Ct)).Refunded);
  var quote=await LaunchQuote(s);var next=await orders.PlaceAsync(CallerFor(s.Customer),new(Guid.NewGuid(),quote.Id,"yape",null),Ct);await Drain();
  await Assert.ThrowsAsync<ApiException>(()=>payments.ReviewManualAsync(s.Admin,next.Id,new(true,quote.Total,"UNIQUE-1","Duplicate reference"),orders,Ct));
 }
}
