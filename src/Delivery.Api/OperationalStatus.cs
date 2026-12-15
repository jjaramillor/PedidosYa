using Delivery.BuildingBlocks;
using Delivery.Modules.Payments;
using Npgsql;
namespace Delivery.Api;

public sealed record OperationalSnapshot(DateTimeOffset ObservedAt,bool WorkerEnabled,int BacklogWarningSeconds,OutboxStatus Outbox,ManualPaymentStatus ManualPayments,string[] Attention);
public static class OperationalStatus
{
 public static async Task<OperationalSnapshot> ReadAsync(Caller caller,NpgsqlDataSource source,PaymentService payments,IConfiguration config,CancellationToken ct)
 {
  caller.RequirePermission("platform.audit.read");
  var outbox=await OutboxMonitor.ReadAsync(source,ct);
  var wallets=await payments.OperationalStatusAsync(caller,ct);
  var worker=config.GetValue("Messaging:RunWorker",true);
  var warning=Math.Clamp(config.GetValue("Operations:BacklogWarningSeconds",120),30,86400);
  var attention=new List<string>();
  if(!worker)attention.Add("worker_disabled");
  if(outbox.Exhausted>0)attention.Add("outbox_exhausted");
  if(outbox.Pending>0&&outbox.OldestPendingSeconds>=warning)attention.Add("outbox_backlog");
  if(wallets.Overdue>0)attention.Add("manual_expiry_overdue");
  if(wallets.RefundPending>0)attention.Add("manual_refund_pending");
  return new(DateTimeOffset.UtcNow,worker,warning,outbox,wallets,attention.ToArray());
 }
}
