using Delivery.BuildingBlocks;
using Delivery.Modules.Support;

namespace Delivery.Tests;
public sealed partial class MvpIntegrationTests
{
    [Fact]
    public async Task Case_claim_is_exclusive_and_state_updates_preserve_current_assignment()
    {
        var s=await PrepareDelivery("card");var support=Service<SupportService>();
        var id=await support.OpenAsync(CallerFor(s.Customer),new(s.Order.Id,"Ayuda","Necesito ayuda",[]),Ct);
        var other=new Caller(s.Owner.Id,true,"second support operator");
        async Task<bool> Claim(Caller caller){try{await support.AssignSelfAsync(caller,id,true,Ct);return true;}catch(ApiException){return false;}}
        var claims=await Task.WhenAll(Claim(s.Admin),Claim(other));Assert.Single(claims,success=>success);
        var winner=claims[0]?s.Admin:other;var loser=claims[0]?other:s.Admin;
        await Assert.ThrowsAsync<ApiException>(()=>support.AssignSelfAsync(loser,id,false,Ct));
        await support.AssignSelfAsync(winner,id,true,Ct);
        await support.UpdateAsync(s.Admin,id,new("investigating","Investigación",null,true),Ct);
        await support.AssignSelfAsync(winner,id,false,Ct);
        await support.AssignSelfAsync(loser,id,true,Ct);
        var history=await support.HistoryAsync(CallerFor(s.Customer),id,Ct);
        Assert.Equal(3,history.Count(item=>item.Kind=="claimed"||item.Kind=="released"));
        await Assert.ThrowsAsync<ApiException>(()=>support.AssignSelfAsync(CallerFor(s.Customer),id,true,Ct));
    }
    [Fact]
    public async Task Case_note_retry_is_unique_conflicting_payload_is_rejected_and_closed_retry_is_safe()
    {
        var s=await PrepareDelivery("card");var support=Service<SupportService>();var customer=CallerFor(s.Customer);
        var id=await support.OpenAsync(customer,new(s.Order.Id,"Mensaje","Consulta",[]),Ct);var operation=Guid.NewGuid();
        await Task.WhenAll(Enumerable.Range(0,3).Select(_=>support.NoteOnceAsync(s.Admin,id,operation,"Respuesta",Ct)));
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM support.notes"));
        await Assert.ThrowsAsync<ApiException>(()=>support.NoteOnceAsync(s.Admin,id,operation,"Otro mensaje",Ct));
        await support.UpdateAsync(s.Admin,id,new("closed","Atendido",null),Ct);
        await support.NoteOnceAsync(s.Admin,id,operation,"Respuesta",Ct);
        await Assert.ThrowsAsync<ApiException>(()=>support.NoteOnceAsync(s.Admin,id,Guid.NewGuid(),"Nuevo",Ct));
        var history=await support.HistoryAsync(customer,id,Ct);Assert.Equal(3,history.Length);
        Assert.Single(history,item=>item.Kind=="note-added");
        await Assert.ThrowsAsync<ApiException>(()=>support.HistoryAsync(s.Courier,id,Ct));
    }
    [Fact]
    public async Task Evidence_append_is_owned_idempotent_and_visible_in_case_history()
    {
        var s=await PrepareDelivery("card");var support=Service<SupportService>();var customer=CallerFor(s.Customer);
        var id=await support.OpenAsync(customer,new(s.Order.Id,"Evidencia","Adjunto información",[]),Ct);
        var document=Guid.Parse(await Document(customer));
        await Task.WhenAll(Enumerable.Range(0,3).Select(_=>support.AddEvidenceAsync(customer,id,document,Ct)));
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM support.evidence"));
        Assert.Single(await support.HistoryAsync(customer,id,Ct),item=>item.Kind=="evidence-added");
        var foreign=Guid.Parse(await Document(s.Courier));
        await Assert.ThrowsAsync<ApiException>(()=>support.AddEvidenceAsync(customer,id,foreign,Ct));
        await support.UpdateAsync(s.Admin,id,new("closed","Completado",null),Ct);
        await support.AddEvidenceAsync(customer,id,document,Ct);
        var next=Guid.Parse(await Document(customer));
        await Assert.ThrowsAsync<ApiException>(()=>support.AddEvidenceAsync(customer,id,next,Ct));
    }
}
