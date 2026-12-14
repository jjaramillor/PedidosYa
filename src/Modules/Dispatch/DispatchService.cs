using Delivery.BuildingBlocks;
using Delivery.Contracts;
using Npgsql;
using static Delivery.BuildingBlocks.ModuleSql;
namespace Delivery.Modules.Dispatch;
public sealed record CourierApplication(string Vehicle,string[] DocumentIds);
public sealed record CourierAvailability(bool Available,Guid ZoneId,Coordinate Location);
public sealed record CourierDecision(string Status,string Reason);
public sealed record CourierProfile(Guid Id,string Vehicle,string Status,bool Available,string[] DocumentIds,string? DecisionReason)
{public Guid? ZoneId {get;init;} public Coordinate? Location {get;init;} public DateTimeOffset? LocatedAt {get;init;}}
public sealed record OfferPreview(string RestaurantName,double? PickupKilometers,double DeliveryKilometers,long EstimatedEarnings,string Currency,string PaymentMethod,long CashToCollect);
public sealed record OfferInfo(Guid Id,Guid OrderId,Guid CourierId,string State,DateTimeOffset ExpiresAt)
{
 public OfferPreview? Preview {get;init;}
}
public sealed class DispatchService(NpgsqlDataSource source,IOrderDirectory orders,IMerchantDirectory merchants,ICoverageDirectory coverage,IIdentityDirectory identities,TimeProvider clock):ICourierDirectory,IDispatchDirectory,IModuleMigration
{
 public async Task ApplyAsync(CancellationToken ct)
 {
  await MigrateAsync(source,typeof(DispatchService).Assembly,"dispatch-001","Delivery.Modules.Dispatch.Infrastructure.001.sql",ct);
  await MigrateAsync(source,typeof(DispatchService).Assembly,"dispatch-002","Delivery.Modules.Dispatch.Infrastructure.002.sql",ct);
 }
 public async Task<AssignmentPolicy> PolicyAsync(Caller caller,Guid branch,CancellationToken ct)
 {
  caller.RequirePermission("configuration.manage");await merchants.BranchAsync(branch,ct);return await ReadPolicyAsync(branch,ct);
 }
 private async Task<AssignmentPolicy> ReadPolicyAsync(Guid branch,CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);await using var query=Command(db,null,"SELECT policy FROM dispatch.branch_policies WHERE branch_id=@branch",("branch",branch));
  return await query.ExecuteScalarAsync(ct) is string json?Decode<AssignmentPolicy>(json):AssignmentPolicy.Default;
 }
 public async Task SavePolicyAsync(Caller caller,Guid branch,SaveAssignmentPolicy request,CancellationToken ct)
 {
  caller.RequirePermission("configuration.manage");Guard.Require(request.Policy is not null,"invalid_assignment_policy","Indica la política de asignación.");request.Policy!.Validate();
  var reason=Guard.Text(request.Reason,"reason",500);await merchants.BranchAsync(branch,ct);
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);await GateAsync(db,tx,"dispatch.assignment",ct);
  await ExecuteAsync(db,tx,"INSERT INTO dispatch.branch_policies(branch_id,policy) VALUES(@branch,@policy::jsonb) ON CONFLICT(branch_id) DO UPDATE SET policy=excluded.policy,updated_at=now()",ct,("branch",branch),("policy",Encode(request.Policy)));
  await AuditAsync(db,tx,caller,"dispatch",branch,"assignment-policy.saved",reason,ct);await tx.CommitAsync(ct);
 }
 public async Task ApplyAsync(Caller caller,CourierApplication request,CancellationToken ct)
 {
  Guard.Require(request.Vehicle is "bicycle" or "motorbike" or "car"&&request.DocumentIds is {Length:>0 and <=10}&&request.DocumentIds.All(id=>Guid.TryParse(id,out _)),"invalid_courier","Datos y documentos de repartidor inválidos.");
  var documents=request.DocumentIds.Select(id=>Guid.Parse(id).ToString()).Order(StringComparer.Ordinal).ToArray();
  Guard.Require(documents.Distinct(StringComparer.Ordinal).Count()==documents.Length,"duplicate_documents","No repitas documentos en la solicitud.");
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);
  await GateAsync(db,tx,"dispatch.application:"+caller.Id,ct);
  await using(var query=Command(db,tx,"SELECT vehicle,documents,status FROM dispatch.couriers WHERE id=@id FOR UPDATE",("id",caller.Id)))
  {
   await using var reader=await query.ExecuteReaderAsync(ct);
   if(await reader.ReadAsync(ct))
   {
    var status=reader.GetString(2);
    Guard.Require(status is "pending" or "rejected","courier_already_reviewed","La solicitud ya fue revisada. Contacta con soporte para modificarla.",409);
    if(status=="pending")
    {
     var unchanged=reader.GetString(0)==request.Vehicle&&Decode<string[]>(reader.GetString(1)).Order(StringComparer.Ordinal).SequenceEqual(documents);
     Guard.Require(unchanged,"application_pending","Ya tienes una solicitud pendiente. Espera la revisión antes de cambiarla.",409);
     return;
    }
   }
  }
  await ExecuteAsync(db,tx,"INSERT INTO dispatch.couriers(id,vehicle,documents,status) VALUES (@id,@vehicle,@documents::jsonb,'pending') ON CONFLICT(id) DO UPDATE SET vehicle=excluded.vehicle,documents=excluded.documents,status='pending',available=false,decision_reason=NULL",ct,("id",caller.Id),("vehicle",request.Vehicle),("documents",Encode(documents)));
  await AuditAsync(db,tx,caller,"dispatch",caller.Id,"courier.applied","application",ct);await tx.CommitAsync(ct);
 }
 public async Task<CourierProfile?> ProfileAsync(Guid courier,CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);await using var query=Command(db,null,"SELECT id,vehicle,status,available,documents,decision_reason,zone_id,latitude,longitude,located_at FROM dispatch.couriers WHERE id=@id",("id",courier));
  await using var reader=await query.ExecuteReaderAsync(ct);
  return await reader.ReadAsync(ct)?new(reader.GetGuid(0),reader.GetString(1),reader.GetString(2),reader.GetBoolean(3),Decode<string[]>(reader.GetString(4)),reader.IsDBNull(5)?null:reader.GetString(5))
   {ZoneId=reader.IsDBNull(6)?null:reader.GetGuid(6),Location=reader.IsDBNull(7)||reader.IsDBNull(8)?null:new(reader.GetDouble(7),reader.GetDouble(8)),LocatedAt=reader.IsDBNull(9)?null:new(reader.GetDateTime(9))}:null;
 }
 public async Task PauseAsync(Caller caller,CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);
  await GateAsync(db,tx,"dispatch.assignment",ct);
  await using var update=Command(db,tx,"UPDATE dispatch.couriers SET available=false WHERE id=@id AND available",("id",caller.Id));
  if(await update.ExecuteNonQueryAsync(ct)>0)await AuditAsync(db,tx,caller,"dispatch",caller.Id,"courier.paused","courier request",ct);
  await tx.CommitAsync(ct);
 }
 public async Task DecideAsync(Caller caller,Guid courier,CourierDecision request,CancellationToken ct)
 {
  caller.RequirePermission("participants.manage");Guard.Require(request.Status is "approved" or "rejected" or "suspended","invalid_courier_status","Estado inválido.");var reason=Guard.Text(request.Reason,"reason",500);
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);
  await GateAsync(db,tx,"dispatch.assignment",ct);
  await using var update=Command(db,tx,"UPDATE dispatch.couriers SET status=@status,available=false,decision_reason=@reason WHERE id=@id",("status",request.Status),("reason",reason),("id",courier));
  Guard.Require(await update.ExecuteNonQueryAsync(ct)==1,"courier_not_found","Repartidor inexistente.",404);
  await AuditAsync(db,tx,caller,"dispatch",courier,"courier.validated",reason,ct);await tx.CommitAsync(ct);
 }
 public async Task<bool> ApprovedAsync(Guid courier,CancellationToken ct)
 {
  if(!await identities.ActiveAsync(courier,ct))return false;
  await using var db=await source.OpenConnectionAsync(ct);await using var command=Command(db,null,"SELECT EXISTS(SELECT 1 FROM dispatch.couriers WHERE id=@id AND status='approved')",("id",courier));return await command.ExecuteScalarAsync(ct) is true;
 }
 public async Task AvailabilityAsync(Caller caller,CourierAvailability request,CancellationToken ct)
 {
  Guard.Require(request.Location is not null&&request.Location.IsValid,"invalid_location","Ubicación inválida.");
  var zone=await coverage.LocateAsync(request.Location!,ct);Guard.Require(zone.ZoneId==request.ZoneId,"invalid_zone","La ubicación no pertenece a la zona.");
  Guard.Require(await ApprovedAsync(caller.Id,ct),"courier_not_approved","Repartidor no aprobado.",403);
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);await GateAsync(db,tx,"dispatch.assignment",ct);
  await using var update=Command(db,tx,"UPDATE dispatch.couriers SET available=@available,zone_id=@zone,latitude=@lat,longitude=@lon,located_at=now() WHERE id=@id AND status='approved'",("available",request.Available),("zone",request.ZoneId),("lat",request.Location!.Latitude),("lon",request.Location.Longitude),("id",caller.Id));
  Guard.Require(await update.ExecuteNonQueryAsync(ct)==1,"courier_not_approved","Repartidor no aprobado.",403);await tx.CommitAsync(ct);
 }
 public Task<CourierCandidate[]> CandidatesAsync(Guid zone,CancellationToken ct)=>ReadCandidatesAsync(zone,Guid.Empty,ct);
 private async Task<CourierCandidate[]> ReadCandidatesAsync(Guid zone,Guid ignoredOrder,CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);await using var query=Command(db,null,"SELECT c.id,c.latitude,c.longitude,c.vehicle FROM dispatch.couriers c WHERE c.status='approved' AND c.available AND c.zone_id=@zone AND c.located_at>now()-interval '2 minutes' AND NOT EXISTS(SELECT 1 FROM dispatch.offers o WHERE o.courier_id=c.id AND o.order_id<>@ignored AND (o.state='accepted' OR (o.state='pending' AND o.expires_at>now())))",("zone",zone),("ignored",ignoredOrder));
  var result=new List<CourierCandidate>();
  await using(var reader=await query.ExecuteReaderAsync(ct))while(await reader.ReadAsync(ct))result.Add(new(reader.GetGuid(0),new(reader.GetDouble(1),reader.GetDouble(2)),reader.GetString(3),1));
  await db.CloseAsync();
  var eligible=new List<CourierCandidate>();foreach(var candidate in result)if(await identities.ActiveAsync(candidate.Id,ct))eligible.Add(candidate);
  return eligible.ToArray();
 }
 public async Task OfferAsync(Guid order,CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);await GateAsync(db,tx,"dispatch.assignment",ct);
  var item=await orders.GetAsync(order,ct);if(item.State is not ("accepted" or "preparing" or "ready"))return;
  var branch=item.Quote.Branch;var zone=await coverage.LocateAsync(branch.Location,ct);var policy=await ReadPolicyAsync(item.BranchId,ct);
  await ExecuteAsync(db,tx,"UPDATE dispatch.offers SET state='expired' WHERE order_id=@id AND state='pending' AND expires_at<=now()",ct,("id",order));
  await using(var active=Command(db,tx,"SELECT EXISTS(SELECT 1 FROM dispatch.offers WHERE order_id=@id AND state IN('pending','accepted'))",("id",order)))if(await active.ExecuteScalarAsync(ct) is true)return;
  var candidates=await CandidatesAsync(zone.ZoneId,ct);
  var rejected=new HashSet<Guid>();
  await using(var query=Command(db,tx,"SELECT courier_id FROM dispatch.offers WHERE order_id=@id AND state IN('rejected','expired')",("id",order)))
  await using(var reader=await query.ExecuteReaderAsync(ct))while(await reader.ReadAsync(ct))rejected.Add(reader.GetGuid(0));
  var courier=policy.Rank(candidates.Where(c=>!rejected.Contains(c.Id)),item,clock.GetUtcNow()).FirstOrDefault();
  if(courier is null){await tx.CommitAsync(ct);return;}
  var offer=Guid.CreateVersion7();
  await ExecuteAsync(db,tx,"INSERT INTO dispatch.offers(id,order_id,courier_id,state,expires_at) VALUES (@id,@order,@courier,'pending',now()+@seconds*interval '1 second')",ct,("id",offer),("order",order),("courier",courier.CourierId),("seconds",policy.OfferSeconds));
  await AuditAsync(db,tx,new(Guid.Empty,false,order.ToString()),"dispatch",order,"delivery.offered","eligible vehicle and capacity; estimated pickup then waiting and distance",ct);await tx.CommitAsync(ct);
 }
 public async Task<OfferInfo[]> OffersAsync(Caller caller,CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);
  await using var query=Command(db,null,"SELECT o.id,o.order_id,o.courier_id,o.state,o.expires_at,c.latitude,c.longitude FROM dispatch.offers o LEFT JOIN dispatch.couriers c ON c.id=o.courier_id WHERE @admin OR o.courier_id=@user ORDER BY o.created_at DESC LIMIT 100",("admin",caller.Can("orders.operate")),("user",caller.Id));
  var rows=new List<(OfferInfo Offer,Coordinate? Location)>();
  await using(var reader=await query.ExecuteReaderAsync(ct))
   while(await reader.ReadAsync(ct)) rows.Add((new(reader.GetGuid(0),reader.GetGuid(1),reader.GetGuid(2),reader.GetString(3),new(reader.GetDateTime(4))),reader.IsDBNull(5)||reader.IsDBNull(6)?null:new(reader.GetDouble(5),reader.GetDouble(6))));
  var result=new List<OfferInfo>();
  foreach(var (offer,location) in rows)
  {
   var enriched=offer;
   if(offer.State=="pending"&&offer.ExpiresAt>DateTimeOffset.UtcNow)
   {
    var order=await orders.GetAsync(offer.OrderId,ct);
    if(order.State is "accepted" or "preparing" or "ready")
     enriched=offer with {Preview=new(order.Quote.Branch.Name,
      location is null?null:Math.Round(Geo.Kilometers(location,order.Quote.Branch.Location),1),
      Math.Round(Geo.Kilometers(order.Quote.Branch.Location,order.Quote.Address.Location),1),
      checked(order.Quote.CourierPay+order.Quote.Tip),order.Quote.Currency,order.Method,order.Method=="cash"?order.Quote.Total:0)};
   }
   result.Add(enriched);
  }
  return result.ToArray();
 }
 public async Task DecideOfferAsync(Caller caller,Guid offer,bool accept,CancellationToken ct)
 {
  Guard.Require(await ApprovedAsync(caller.Id,ct),"courier_not_approved","Repartidor no aprobado.",403);
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);await GateAsync(db,tx,"dispatch.assignment",ct);
  Guid order;string state;DateTime expiry;
  await using(var query=Command(db,tx,"SELECT order_id,state,expires_at FROM dispatch.offers WHERE id=@id AND courier_id=@user FOR UPDATE",("id",offer),("user",caller.Id)))
  {await using var reader=await query.ExecuteReaderAsync(ct);Guard.Require(await reader.ReadAsync(ct),"offer_not_found","Oferta inexistente.",404);order=reader.GetGuid(0);state=reader.GetString(1);expiry=reader.GetDateTime(2);}
  if(state==(accept?"accepted":"rejected"))return;
  var current=await orders.GetAsync(order,ct);
  Guard.Require(state=="pending"&&expiry>DateTime.UtcNow&&current.State is "accepted" or "preparing" or "ready","offer_expired","Oferta vencida o no elegible.",409);
  if(accept)
  {
   await using var busy=Command(db,tx,"SELECT EXISTS(SELECT 1 FROM dispatch.offers WHERE courier_id=@user AND state='accepted')",("user",caller.Id));
   Guard.Require(await busy.ExecuteScalarAsync(ct) is not true,"courier_busy","Ya tienes una entrega activa.",409);
   var zone=await coverage.LocateAsync(current.Quote.Branch.Location,ct);var policy=await ReadPolicyAsync(current.BranchId,ct);
   var candidate=(await ReadCandidatesAsync(zone.ZoneId,order,ct)).SingleOrDefault(candidate=>candidate.Id==caller.Id);
   Guard.Require(candidate is not null&&policy.Evaluate(candidate,current,clock.GetUtcNow()) is not null,"courier_ineligible","Ya no cumples disponibilidad, ubicación, vehículo o capacidad para este pedido.",409);
  }
  await ExecuteAsync(db,tx,"UPDATE dispatch.offers SET state=@state WHERE id=@id",ct,("state",accept?"accepted":"rejected"),("id",offer));
  if(accept)await Outbox.EnqueueAsync(db,tx,"dispatch.assigned.v1",new{OrderId=order,CourierId=caller.Id},caller.Correlation,ct);
  await AuditAsync(db,tx,caller,"dispatch",order,accept?"offer.accepted":"offer.rejected","courier decision",ct);await tx.CommitAsync(ct);
 }
 public async Task<Guid?> AssignedAsync(Guid order,CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);await using var command=Command(db,null,"SELECT courier_id FROM dispatch.offers WHERE order_id=@id AND state IN('accepted','completed') ORDER BY created_at DESC LIMIT 1",("id",order));return await command.ExecuteScalarAsync(ct) is Guid id?id:null;
 }
 public async Task CompleteAsync(Guid order,CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);await ExecuteAsync(db,null,"UPDATE dispatch.offers SET state='completed' WHERE order_id=@id AND state='accepted'",ct,("id",order));
 }
 public async Task CancelAsync(Guid order,CancellationToken ct)
 {
  await using var db=await source.OpenConnectionAsync(ct);await ExecuteAsync(db,null,"UPDATE dispatch.offers SET state='cancelled' WHERE order_id=@id AND state IN('pending','accepted')",ct,("id",order));
 }
 public async Task ReassignAsync(Caller caller,Guid order,Guid courier,string reason,IDeliveryDirectory deliveries,CancellationToken ct)
 {
  caller.RequirePermission("orders.operate");reason=Guard.Text(reason,"reason",500);
  await using var session=await SessionGateAsync(source,"fulfillment:"+order,ct);
  Guard.Require(await deliveries.CanReassignAsync(order,ct),"delivery_already_picked","Una entrega recogida no puede reasignarse.",409);
  var item=await orders.GetAsync(order,ct);Guard.Require(item.State is "accepted" or "preparing" or "ready","order_not_assignable","Pedido no asignable.",409);
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);await GateAsync(db,tx,"dispatch.assignment",ct);
  await using(var assigned=Command(db,tx,"SELECT EXISTS(SELECT 1 FROM dispatch.offers WHERE order_id=@order AND courier_id=@courier AND state='accepted')",("order",order),("courier",courier)))if(await assigned.ExecuteScalarAsync(ct) is true)return;
  var zone=await coverage.LocateAsync(item.Quote.Branch.Location,ct);var policy=await ReadPolicyAsync(item.BranchId,ct);
  var candidate=(await ReadCandidatesAsync(zone.ZoneId,order,ct)).SingleOrDefault(candidate=>candidate.Id==courier);
  Guard.Require(candidate is not null&&policy.Evaluate(candidate,item,clock.GetUtcNow()) is not null,"courier_ineligible","Repartidor no elegible por disponibilidad, zona, vehículo, radio o capacidad.",409);
  await ExecuteAsync(db,tx,"UPDATE dispatch.offers SET state='cancelled' WHERE order_id=@id AND state IN('pending','accepted')",ct,("id",order));
  await ExecuteAsync(db,tx,"INSERT INTO dispatch.offers(id,order_id,courier_id,state,expires_at) VALUES (@id,@order,@courier,'accepted',now())",ct,("id",Guid.CreateVersion7()),("order",order),("courier",courier));
  await Outbox.EnqueueAsync(db,tx,"dispatch.assigned.v1",new{OrderId=order,CourierId=courier},caller.Correlation,ct);await AuditAsync(db,tx,caller,"dispatch",order,"courier.reassigned",reason,ct);await tx.CommitAsync(ct);
 }
 public async Task<object[]> CouriersAsync(Caller caller,CancellationToken ct)
 {
  caller.RequirePermission("participants.manage");await using var db=await source.OpenConnectionAsync(ct);await using var query=Command(db,null,"SELECT id,vehicle,status,available,documents FROM dispatch.couriers ORDER BY id LIMIT 200");
  await using var reader=await query.ExecuteReaderAsync(ct);var result=new List<object>();while(await reader.ReadAsync(ct))result.Add(new{Id=reader.GetGuid(0),Vehicle=reader.GetString(1),Status=reader.GetString(2),Available=reader.GetBoolean(3),DocumentIds=Decode<string[]>(reader.GetString(4))});return result.ToArray();
 }
 public async Task PurgeAvailabilityAsync(CancellationToken ct)
 {
  // Availability positions older than 24h are not eligible for dispatch (freshness is 2 minutes).
  // The delivery's separate active tracking and accepted assignment are deliberately preserved.
  await using var db=await source.OpenConnectionAsync(ct);await using var tx=await db.BeginTransactionAsync(ct);
  await GateAsync(db,tx,"dispatch.assignment",ct);
  await ExecuteAsync(db,tx,"UPDATE dispatch.couriers SET available=false,zone_id=NULL,latitude=NULL,longitude=NULL,located_at=NULL WHERE located_at<@cutoff",ct,("cutoff",clock.GetUtcNow().AddHours(-24)));
  await tx.CommitAsync(ct);
 }
}

