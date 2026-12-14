using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Delivery.Modules.Merchants;
using Delivery.BuildingBlocks;

namespace Delivery.Tests;
public sealed partial class MvpIntegrationTests
{
    [Fact]
    public async Task Stable_product_draft_retries_create_one_paused_copy_and_preserve_original()
    {
        var s=await PrepareDelivery("card");var merchants=Service<MerchantService>();var branch=s.Order.BranchId;
        var original=(await merchants.ProductsAsync(branch,[],Ct)).Single();
        var id=Guid.NewGuid();var option=Guid.NewGuid();
        var draft=new SaveProduct("Lunch (copia)","Meals","Borrador",null,[],2600,0,false,
            [new(option,"Extra",150,"Extras",0,1)]);
        for(var i=0;i<2;i++)await merchants.SaveProductAsync(s.Owner,branch,id,draft,Ct);
        var rows=await merchants.ProductsAsync(branch,[],Ct);
        Assert.Equal(2,rows.Length);
        var unchanged=rows.Single(row=>row.Id==original.Id);
        Assert.Equal(original.Name,unchanged.Name);Assert.Equal(original.Price,unchanged.Price);
        Assert.Equal(original.Stock,unchanged.Stock);Assert.Equal(original.Available,unchanged.Available);
        Assert.Equal(original.Modifiers.Select(m=>m.Id),unchanged.Modifiers.Select(m=>m.Id));
        var copy=rows.Single(row=>row.Id==id);Assert.False(copy.Available);Assert.Equal(0,copy.Stock);Assert.Equal(option,copy.Modifiers.Single().Id);
        await merchants.SaveProductAsync(s.Owner,branch,id,draft with {Modifiers=[new(option,"Extra editado",200,"Extras",1,1)]},Ct);
        Assert.Equal(option,(await merchants.ProductsAsync(branch,[id],Ct)).Single().Modifiers.Single().Id);
    }
    [Fact]
    public async Task Branch_pause_is_partial_private_bounded_and_audited_only_on_change()
    {
        var s=await PrepareDelivery("card");var merchants=Service<MerchantService>();var branch=s.Order.BranchId;
        var before=await merchants.BranchAsync(branch,Ct);
        await merchants.SaveBranchAsync(s.Owner,before.MerchantId,branch,new("Updated branch",before.Location,1234,42,true,
            Enumerable.Range(0,7).Select(day=>new OpeningWindow(day,0,1440)).ToArray(),null),Ct);
        using var client=fixture.Factory.CreateClient();
        client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.OwnerSession.AccessToken);
        var input=new ChangeBranchPause(fixture.Clock.GetUtcNow().AddMinutes(20),"Kitchen capacity");
        for(var i=0;i<2;i++)Assert.True((await client.PutAsJsonAsync($"/api/v1/merchant/branches/{branch}/pause",input)).IsSuccessStatusCode);
        var paused=await merchants.BranchAsync(branch,Ct);
        Assert.False(paused.Open);Assert.Equal("Updated branch",paused.Name);Assert.Equal(1234,paused.MinimumOrder);Assert.Equal(42,paused.PreparationMinutes);
        Assert.Equal(1,await fixture.CountAsync("SELECT count(*) FROM platform.audit WHERE action='branch.pause-changed'"));
        client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",s.Customer.AccessToken);
        Assert.Equal(HttpStatusCode.Forbidden,(await client.PutAsJsonAsync($"/api/v1/merchant/branches/{branch}/pause",new ChangeBranchPause(null,"Not owner"))).StatusCode);
        await merchants.PauseAsync(s.Owner,branch,new(null,"Resume kitchen"),Ct);
        Assert.True((await merchants.BranchAsync(branch,Ct)).Open);
        await Assert.ThrowsAsync<ApiException>(()=>merchants.PauseAsync(s.Owner,branch,new(fixture.Clock.GetUtcNow().AddDays(2),"Too long"),Ct));
        await Assert.ThrowsAsync<ApiException>(()=>merchants.PauseAsync(s.Owner,branch,new(null,""),Ct));
    }
}
