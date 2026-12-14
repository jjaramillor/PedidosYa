using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Delivery.BuildingBlocks;
using Delivery.Modules.Customers;
using Delivery.Modules.Orders;

namespace Delivery.Tests;

public sealed partial class MvpIntegrationTests
{
    [Fact]
    public async Task Ratings_are_private_first_write_wins_and_audited_once()
    {
        var s = await CompleteCardDelivery();
        var customer = CallerFor(s.Customer);
        var service = Service<CustomerService>();
        var orders = Service<OrderService>();
        Assert.Null(await service.RatingAsync(customer, s.Order.Id, orders, Ct));
        using var client = fixture.Factory.CreateClient();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", s.Customer.AccessToken);
        var initial = await client.GetAsync($"/api/v1/orders/{s.Order.Id}/rating");
        Assert.True(initial.IsSuccessStatusCode);
        await Task.WhenAll(Enumerable.Range(0, 3).Select(_ => service.RateAsync(customer, s.Order.Id, new(5, 4, "Gracias"), orders, Ct)));
        await service.RateAsync(customer, s.Order.Id, new(1, 1, "Changed"), orders, Ct);
        var saved = await client.GetFromJsonAsync<RatingView>($"/api/v1/orders/{s.Order.Id}/rating");
        Assert.Equal(5, saved!.MerchantStars);
        Assert.Equal(4, saved.CourierStars);
        Assert.Equal("Gracias", saved.Comment);
        Assert.Equal(1, await fixture.CountAsync("SELECT count(*) FROM platform.audit WHERE action='order.rated'"));
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", s.CourierSession.AccessToken);
        Assert.Equal(HttpStatusCode.Forbidden, (await client.GetAsync($"/api/v1/orders/{s.Order.Id}/rating")).StatusCode);
        var error = await Assert.ThrowsAsync<ApiException>(() => service.RateAsync(customer, s.Order.Id, new(0, 6, "Invalid"), orders, Ct));
        Assert.NotNull(error);
    }
}
