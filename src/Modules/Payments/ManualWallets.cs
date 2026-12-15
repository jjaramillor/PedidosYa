using Delivery.BuildingBlocks;
using Delivery.Contracts;
using Npgsql;
using static Delivery.BuildingBlocks.ModuleSql;
namespace Delivery.Modules.Payments;

public sealed record WalletSettings(string Method,bool Enabled,string Holder,string Account,string QrUrl,int Minutes=15);
public sealed record SaveWallet(bool Enabled,string Holder,string Account,string QrUrl,int Minutes,string Reason);
public sealed record ManualReview(bool Accepted,long Amount,string Reference,string Reason);
public sealed record ManualRefund(Guid OperationId,long Amount,string Reference,string Reason);
public sealed record ManualQueueRow(Guid OrderId,string Method,string State,long Amount,DateTime ExpiresAt,string? CustomerReference);
public sealed record ManualQueuePage(ManualQueueRow[] Rows,long Total,int Page,int PageSize);
public sealed record ManualPaymentStatus(long AwaitingVerification,long Overdue,long RefundPending);
public sealed record ManualPayment(PaymentInfo Payment,WalletSettings Destination,DateTimeOffset ExpiresAt,string? Reference,string? CustomerReference)
{public string? OrderState{get;init;}}

public sealed partial class PaymentService
{
 public async Task<ManualPaymentStatus> OperationalStatusAsync(Caller caller,CancellationToken ct)
 {
  caller.RequirePermission("platform.audit.read");
  await using var query=source.CreateCommand("""
   SELECT count(*) FILTER(WHERE state='awaiting_verification'),
   count(*) FILTER(WHERE state='awaiting_verification' AND expires_at<=clock_timestamp()),
   count(*) FILTER(WHERE state='refund_pending')
   FROM payments.payments WHERE method IN('yape','plin') AND state IN('awaiting_verification','refund_pending')
   """);
  await using var reader=await query.ExecuteReaderAsync(ct);await reader.ReadAsync(ct);
  return new(reader.GetInt64(0),reader.GetInt64(1),reader.GetInt64(2));
 }
 public static bool IsManual(string method)=>method is "yape" or "plin";
 public async Task<bool> MethodEnabledAsync(string method,CancellationToken ct)=>IsManual(method)?(await WalletSettingsAsync(ct)).Any(row=>row.Method==method&&row.Enabled):method=="cash"||method=="card"&&options.Value.Provider is "sandbox" or "mercadopago";
 private static string AccountKey(string account)=>string.Concat(account.Where(char.IsLetterOrDigit)).ToUpperInvariant();
 public async Task<WalletSettings[]> WalletSettingsAsync(CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);await using var query=Command(db,null,"SELECT method,enabled,holder,account,qr_url,minutes FROM payments.wallet_settings ORDER BY method");
  await using var reader=await query.ExecuteReaderAsync(ct);var rows=new List<WalletSettings>();
  while(await reader.ReadAsync(ct))rows.Add(new(reader.GetString(0),reader.GetBoolean(1),reader.GetString(2),reader.GetString(3),reader.GetString(4),reader.GetInt32(5)));return rows.ToArray();
 }
 public async Task SaveWalletAsync(Caller caller,string method,SaveWallet request,CancellationToken ct)
 {
  caller.RequirePermission("finance.manage");Guard.Require(IsManual(method),"invalid_wallet","Billetera inválida.");var reason=Guard.Text(request.Reason,"reason",500);
  var holder=request.Holder?.Trim()??"";var account=request.Account?.Trim()??"";var qr=request.QrUrl?.Trim()??"";
  Guard.Require(holder.Length<=200&&account.Length<=100&&qr.Length<=2000&&request.Minutes is >=5 and <=60,"invalid_wallet_configuration","Revisa los datos y plazo de 5 a 60 minutos.");
  Guard.Require(!request.Enabled||holder.Length>0&&AccountKey(account).Length>0&&Uri.TryCreate(qr,UriKind.Absolute,out var uri)&&uri.Scheme=="https","wallet_not_configured","Para habilitar, configura titular, cuenta y URL HTTPS del QR verificado.");
  Guard.Require(qr.Length==0||Uri.TryCreate(qr,UriKind.Absolute,out var image)&&image.Scheme=="https","invalid_qr","El QR debe usar HTTPS.");
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);
  await ExecuteAsync(db,tx,"UPDATE payments.wallet_settings SET enabled=@enabled,holder=@holder,account=@account,qr_url=@qr,minutes=@minutes WHERE method=@method",ct,("enabled",request.Enabled),("holder",holder),("account",account),("qr",qr),("minutes",request.Minutes),("method",method));
  await AuditAsync(db,tx,caller,"payments",Guid.Empty,"wallet.configured",reason,ct);await tx.CommitAsync(ct);
 }
 private async Task<PaymentResult> CreateManualAsync(Guid order,Guid customer,long amount,string currency,string method,CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);await GateAsync(db,tx,"payment:"+order,ct);
  await using(var exists=Command(db,tx,"SELECT id,state FROM payments.payments WHERE order_id=@order",("order",order)))
  {await using var reader=await exists.ExecuteReaderAsync(ct);if(await reader.ReadAsync(ct))return new(reader.GetGuid(0),reader.GetString(1),null);}
  var destination=(await WalletSettingsAsync(ct)).Single(row=>row.Method==method);
  Guard.Require(destination.Enabled&&!string.IsNullOrWhiteSpace(destination.Account)&&!string.IsNullOrWhiteSpace(destination.Holder)&&Uri.TryCreate(destination.QrUrl,UriKind.Absolute,out var uri)&&uri.Scheme=="https","wallet_disabled","Este medio de pago aún no está habilitado.",422);
  var id=Guid.CreateVersion7();
  await ExecuteAsync(db,tx,"""
   INSERT INTO payments.payments(id,order_id,customer_id,amount,currency,method,state,provider_id,manual_details,expires_at)
   VALUES(@id,@order,@customer,@amount,@currency,@method,'awaiting_verification',@provider,@details::jsonb,clock_timestamp()+make_interval(mins=>@minutes))
   """,ct,("id",id),("order",order),("customer",customer),("amount",amount),("currency",currency),("method",method),("provider","manual:"+order),("details",Encode(destination)),("minutes",destination.Minutes));
  await tx.CommitAsync(ct);return new(id,"awaiting_verification",null);
 }
 public async Task<ManualPayment> ManualInfoAsync(Guid order,CancellationToken ct)
 {
  var info=await InfoAsync(order,ct);Guard.Require(IsManual(info.Method),"not_manual_payment","Este pedido no usa billetera manual.",404);
  await using var db=await source.OpenConnectionAsync(ct);await using var query=Command(db,null,"SELECT manual_details,expires_at,(SELECT reference FROM payments.manual_receipts r WHERE r.payment_id=p.id),(SELECT reference FROM payments.manual_claims c WHERE c.payment_id=p.id) FROM payments.payments p WHERE order_id=@order",("order",order));
  await using var reader=await query.ExecuteReaderAsync(ct);await reader.ReadAsync(ct);
  return new(info,Decode<WalletSettings>(reader.GetString(0)),new(reader.GetDateTime(1)),reader.IsDBNull(2)?null:reader.GetString(2),reader.IsDBNull(3)?null:reader.GetString(3));
 }
 public async Task ReportManualAsync(Caller caller,Guid order,string reference,CancellationToken ct)
 {
  reference=Guard.Text(reference,"reference",100).ToUpperInvariant();
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);await GateAsync(db,tx,"payment:"+order,ct);
  await using(var owner=Command(db,tx,"SELECT customer_id FROM payments.payments WHERE order_id=@order",("order",order)))Guard.Require(await owner.ExecuteScalarAsync(ct) is Guid customer&&customer==caller.Id,"payment_access_denied","Pago no autorizado.",403);
  var details=await ManualInfoAsync(order,ct);
  if(details.CustomerReference is not null){Guard.Require(details.CustomerReference==reference,"claim_conflict","Ya se reportó otra referencia. Contacta con soporte para corregirla.",409);return;}
  Guard.Require(details.Payment.State=="awaiting_verification"&&details.ExpiresAt>DateTimeOffset.UtcNow,"manual_not_pending","El plazo terminó o el pago ya fue revisado. Contacta con soporte si pagaste.",409);
  await ExecuteAsync(db,tx,"INSERT INTO payments.manual_claims(payment_id,reference) VALUES(@id,@reference)",ct,("id",details.Payment.Id),("reference",reference));
  await AuditAsync(db,tx,caller,"payments",order,"manual.reported","customer report, not verification",ct);await tx.CommitAsync(ct);
 }
 public async Task<object[]> ManualQueueAsync(Caller caller,CancellationToken ct)
 {
  caller.RequirePermission("finance.manage");await using var db=await source.OpenConnectionAsync(ct);
  await using var query=Command(db,null,"SELECT order_id,method,state,amount,expires_at FROM payments.payments WHERE method IN('yape','plin') AND state IN('awaiting_verification','refund_pending','expired','cancelled','rejected') ORDER BY CASE state WHEN 'refund_pending' THEN 0 WHEN 'awaiting_verification' THEN 1 ELSE 2 END,created_at DESC LIMIT 200");
  await using var reader=await query.ExecuteReaderAsync(ct);var rows=new List<object>();
  while(await reader.ReadAsync(ct))rows.Add(new{OrderId=reader.GetGuid(0),Method=reader.GetString(1),State=reader.GetString(2),Amount=reader.GetInt64(3),ExpiresAt=reader.GetDateTime(4)});return rows.ToArray();
 }
 public async Task<ManualQueuePage> SearchManualQueueAsync(Caller caller,string? state,string? method,bool reportedOnly,int page,int pageSize,CancellationToken ct)
 {
  caller.RequirePermission("finance.manage");state=state?.Trim()??"";method=method?.Trim()??"";
  Guard.Require(state is "" or "awaiting_verification" or "refund_pending" or "expired" or "cancelled" or "rejected" or "captured" or "refunded","invalid_payment_state","Estado de pago inválido.");
  Guard.Require(method is "" or "yape" or "plin","invalid_wallet","Billetera inválida.");
  Guard.Require(page is >=1 and <=100000&&pageSize is >=1 and <=100,"invalid_page","Página o tamaño inválido.");
  const string filter="""
   FROM payments.payments p LEFT JOIN payments.manual_claims c ON c.payment_id=p.id
   WHERE p.method IN('yape','plin') AND (@method='' OR p.method=@method)
   AND ((@state='' AND p.state IN('awaiting_verification','refund_pending','expired','cancelled','rejected')) OR p.state=@state)
   AND (NOT @reported OR c.payment_id IS NOT NULL)
   """;
  await using var db=await source.OpenConnectionAsync(ct);
  await using var tx=await db.BeginTransactionAsync(System.Data.IsolationLevel.RepeatableRead,ct);
  var parameters=new (string,object?)[]{("method",method),("state",state),("reported",reportedOnly)};
  long total;
  await using(var count=Command(db,tx,"SELECT count(*) "+filter,parameters))total=(long)(await count.ExecuteScalarAsync(ct))!;
  await using var query=Command(db,tx,"SELECT p.order_id,p.method,p.state,p.amount,p.expires_at,c.reference "+filter+" ORDER BY CASE p.state WHEN 'refund_pending' THEN 0 WHEN 'awaiting_verification' THEN 1 ELSE 2 END,CASE WHEN p.state='awaiting_verification' THEN p.expires_at END ASC,p.created_at ASC,p.id ASC LIMIT @limit OFFSET @offset",[..parameters,("limit",pageSize),("offset",(page-1)*pageSize)]);
  var rows=new List<ManualQueueRow>();
  await using(var reader=await query.ExecuteReaderAsync(ct))while(await reader.ReadAsync(ct))rows.Add(new(reader.GetGuid(0),reader.GetString(1),reader.GetString(2),reader.GetInt64(3),reader.GetDateTime(4),reader.IsDBNull(5)?null:reader.GetString(5)));
  await tx.CommitAsync(ct);return new(rows.ToArray(),total,page,pageSize);
 }
 public async Task ReviewManualAsync(Caller caller,Guid order,ManualReview request,IOrderDirectory orders,CancellationToken ct)
 {
  caller.RequirePermission("finance.manage");var reason=Guard.Text(request.Reason,"reason",500);
  var reference=request.Accepted?Guard.Text(request.Reference,"reference",100).ToUpperInvariant():"";
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);
  await GateAsync(db,tx,"manual-reference:"+reference,ct);await GateAsync(db,tx,"payment:"+order,ct);
  var info=await InfoAsync(order,ct);Guard.Require(IsManual(info.Method),"not_manual_payment","No es un pago manual.",409);
  var details=await ManualInfoAsync(order,ct);
  if(request.Accepted)
  {
   Guard.Require(request.Amount==info.Amount&&request.Amount>0,"manual_amount_mismatch","Verifica el abono exacto por el total del pedido.",409);
   if(details.Reference is not null){Guard.Require(details.Reference==reference,"manual_reference_conflict","Ya se verificó con otra referencia.",409);return;}
   await using(var prior=Command(db,tx,"SELECT EXISTS(SELECT 1 FROM payments.manual_receipts WHERE account=@account AND reference=@reference)",("account",AccountKey(details.Destination.Account)),("reference",reference)))Guard.Require(await prior.ExecuteScalarAsync(ct) is false,"manual_reference_used","La referencia ya se aplicó a otro pedido.",409);
   var current=await orders.GetAsync(order,ct);
   var pending=current.State=="payment_pending"&&info.State=="awaiting_verification"&&details.ExpiresAt>DateTimeOffset.UtcNow;
   // A real late receipt must be recorded, but must not revive an expired/cancelled order.
   await ExecuteAsync(db,tx,"INSERT INTO payments.manual_receipts(payment_id,account,reference,amount,actor_id,reason) VALUES(@id,@account,@reference,@amount,@actor,@reason)",ct,("id",info.Id),("account",AccountKey(details.Destination.Account)),("reference",reference),("amount",request.Amount),("actor",caller.Id),("reason",reason));
   await ExecuteAsync(db,tx,"UPDATE payments.payments SET captured=amount,state=@state,updated_at=now() WHERE id=@id",ct,("id",info.Id),("state",pending?"captured":"refund_pending"));
   await Outbox.EnqueueAsync(db,tx,"payments.state-changed.v1",new{OrderId=order,State=pending?"captured":"rejected"},caller.Correlation,ct);
  }
  else
  {
   Guard.Require(info.Captured==0,"manual_receipt_exists","Ya existe un abono. Registra la devolución real.",409);
   if(info.State=="rejected")return;
   await ExecuteAsync(db,tx,"UPDATE payments.payments SET state='rejected',updated_at=now() WHERE id=@id",ct,("id",info.Id));
   await Outbox.EnqueueAsync(db,tx,"payments.state-changed.v1",new{OrderId=order,State="rejected"},caller.Correlation,ct);
  }
  await AuditAsync(db,tx,caller,"payments",order,request.Accepted?"manual.received":"manual.rejected",reason,ct);await tx.CommitAsync(ct);
 }
 public async Task RefundManualAsync(Caller caller,Guid order,ManualRefund request,IOrderDirectory orders,CancellationToken ct)
 {
  caller.RequirePermission("finance.manage");var reason=Guard.Text(request.Reason,"reason",500);var reference=Guard.Text(request.Reference,"reference",100).ToUpperInvariant();
  Guard.Require(request.OperationId!=Guid.Empty&&request.Amount>0,"invalid_refund","Importe/operación inválidos.");
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);await GateAsync(db,tx,"manual-refund:"+reference,ct);await GateAsync(db,tx,"payment:"+order,ct);
  var info=await InfoAsync(order,ct);Guard.Require(IsManual(info.Method),"not_manual_payment","No es una billetera manual.",409);
  Guard.Require((await orders.GetAsync(order,ct)).State is "cancelled" or "returned" or "closed" or "delivered","manual_refund_order_active","Cancela o finaliza el pedido antes de registrar la devolución.",409);
  await using(var previous=Command(db,tx,"SELECT payment_id,amount,external_reference FROM payments.refunds WHERE id=@id",("id",request.OperationId)))
  {await using var reader=await previous.ExecuteReaderAsync(ct);if(await reader.ReadAsync(ct)){Guard.Require(reader.GetGuid(0)==info.Id&&reader.GetInt64(1)==request.Amount&&reader.GetString(2)==reference,"refund_key_conflict","La operación ya corresponde a otra devolución.",409);return;}}
  Guard.Require(request.Amount<=info.Captured-info.Refunded,"refund_exceeds_capture","La devolución supera el saldo recibido.",409);
  await using(var used=Command(db,tx,"SELECT EXISTS(SELECT 1 FROM payments.refunds WHERE external_reference=@reference)",("reference",reference)))Guard.Require(await used.ExecuteScalarAsync(ct) is false,"refund_reference_used","Referencia de devolución ya utilizada.",409);
  await ExecuteAsync(db,tx,"INSERT INTO payments.refunds(id,payment_id,amount,state,reason,actor_id,external_reference) VALUES(@id,@payment,@amount,'completed',@reason,@actor,@reference)",ct,("id",request.OperationId),("payment",info.Id),("amount",request.Amount),("reason",reason),("actor",caller.Id),("reference",reference));
  if(info.Refunded+request.Amount==info.Captured)await ExecuteAsync(db,tx,"UPDATE payments.payments SET state='refunded',updated_at=now() WHERE id=@id",ct,("id",info.Id));
  await Outbox.EnqueueAsync(db,tx,"payments.refunded.v1",new{OrderId=order,Amount=request.Amount,OperationId=request.OperationId},caller.Correlation,ct);
  await AuditAsync(db,tx,caller,"payments",order,"manual.refunded",reason,ct);await tx.CommitAsync(ct);
 }
 public async Task ExpireManualAsync(CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);var ids=new List<Guid>();
  await using(var query=Command(db,null,"SELECT order_id FROM payments.payments WHERE state='awaiting_verification' AND expires_at<=clock_timestamp() LIMIT 100"))
  await using(var reader=await query.ExecuteReaderAsync(ct))while(await reader.ReadAsync(ct))ids.Add(reader.GetGuid(0));
  foreach(var id in ids)
  {
   await using var tx=await db.BeginTransactionAsync(ct);await GateAsync(db,tx,"payment:"+id,ct);
   await using var update=Command(db,tx,"UPDATE payments.payments SET state='expired',updated_at=now() WHERE order_id=@id AND state='awaiting_verification' AND expires_at<=clock_timestamp()",("id",id));
   if(await update.ExecuteNonQueryAsync(ct)>0)await Outbox.EnqueueAsync(db,tx,"payments.state-changed.v1",new{OrderId=id,State="rejected"},id.ToString(),ct);
   await tx.CommitAsync(ct);
  }
 }
}
