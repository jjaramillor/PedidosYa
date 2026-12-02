using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Delivery.BuildingBlocks;
using Delivery.Contracts;
using Delivery.Modules.Merchants;

namespace Delivery.Tests;

public sealed partial class MvpIntegrationTests
{
    [Fact]
    public async Task Inventory_shortcuts_preserve_catalogue_reject_stale_stock_and_enforce_manager_access()
    {
        var s=await PrepareDelivery("card");var service=Service<MerchantService>();
        var branch=s.Order.BranchId;var product=Assert.Single(await service.ProductsAsync(branch,[],Ct));
        var originalStock=product.Stock;
        await service.ChangeInventoryAsync(s.Owner,branch,product.Id,new(null,null,false),Ct);
        var paused=Assert.Single(await service.ProductsAsync(branch,[],Ct));
        Assert.False(paused.Available);Assert.Equal(originalStock,paused.Stock);Assert.Equal(product.Price,paused.Price);
        await service.ChangeInventoryAsync(s.Owner,branch,product.Id,new(null,null,true),Ct);
        await service.ReserveStockAsync(Guid.NewGuid(),branch,[new BasketLine(product.Id,1,[])],Ct);
        Assert.Equal(409,(await Assert.ThrowsAsync<ApiException>(()=>service.ChangeInventoryAsync(s.Owner,branch,product.Id,new(50,originalStock,null),Ct))).StatusCode);
        Assert.Equal(originalStock-1,Assert.Single(await service.ProductsAsync(branch,[],Ct)).Stock);
        var operatorAccount=await Register("inventory-operator@mvp.test");var actor=CallerFor(operatorAccount);
        await service.SetMemberAsync(s.Owner,branch,actor.Id,"operator",Ct);
        Assert.Equal(403,(await Assert.ThrowsAsync<ApiException>(()=>service.ChangeInventoryAsync(actor,branch,product.Id,new(null,null,false),Ct))).StatusCode);
        await service.SetMemberAsync(s.Owner,branch,actor.Id,"manager",Ct);
        using var client=fixture.Factory.CreateClient();client.DefaultRequestHeaders.Authorization=new AuthenticationHeaderValue("Bearer",operatorAccount.AccessToken);
        Assert.Equal(HttpStatusCode.NoContent,(await client.PatchAsJsonAsync($"/api/v1/merchant/branches/{branch}/products/{product.Id}/inventory",new{stock=50,expectedStock=originalStock-1})).StatusCode);
        var updated=Assert.Single(await service.ProductsAsync(branch,[],Ct));
        Assert.Equal(50,updated.Stock);Assert.Equal(product.Name,updated.Name);Assert.Equal(product.Price,updated.Price);Assert.True(updated.Available);
        Assert.Equal(404,(await Assert.ThrowsAsync<ApiException>(()=>service.ChangeInventoryAsync(s.Owner,branch,Guid.NewGuid(),new(null,null,false),Ct))).StatusCode);
        Assert.Equal(400,(await Assert.ThrowsAsync<ApiException>(()=>service.ChangeInventoryAsync(s.Owner,branch,product.Id,new(-1,50,null),Ct))).StatusCode);
    }
}
