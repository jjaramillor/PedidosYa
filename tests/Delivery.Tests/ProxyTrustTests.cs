using System.Net;
using System.Net.Http.Json;
using Delivery.Api;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.Configuration;

namespace Delivery.Tests;
public sealed class ProxyTrustTests
{
 private static IConfiguration Configuration(params string[] proxies)
 {
  var values=new Dictionary<string,string?>{{"Forwarding:Enabled","true"}};
  for(var i=0;i<proxies.Length;i++)values["Forwarding:TrustedProxies:"+i]=proxies[i];
  return new ConfigurationBuilder().AddInMemoryCollection(values).Build();
 }
 [Theory]
 [InlineData("10.0.0.10",true)]
 [InlineData("10.0.0.99",false)]
 public async Task Forwarded_scheme_and_client_address_are_accepted_only_from_explicit_proxy(string peer,bool trusted)
 {
  var builder=WebApplication.CreateBuilder(new WebApplicationOptions{EnvironmentName="Development"});
  builder.WebHost.UseTestServer();
  await using var app=builder.Build();
   app.Use((context,next)=>{context.Connection.RemoteIpAddress=IPAddress.Parse(peer);return next(context);});
   app.UseForwardedHeaders(ProxyTrust.Configure(Configuration("10.0.0.10"))!);
   app.Run(context=>context.Response.WriteAsJsonAsync(new{Scheme=context.Request.Scheme,Remote=context.Connection.RemoteIpAddress!.ToString(),Host=context.Request.Host.Host}));
  await app.StartAsync();
  using var client=app.GetTestClient();using var request=new HttpRequestMessage(HttpMethod.Get,"http://pilot.example/");
  request.Headers.Add("X-Forwarded-For","198.51.100.10");request.Headers.Add("X-Forwarded-Proto","https");request.Headers.Add("X-Forwarded-Host","attacker.example");
  var response=await client.SendAsync(request);var result=await response.Content.ReadFromJsonAsync<ProxyResult>();
  Assert.Equal(trusted?"https":"http",result!.Scheme);Assert.Equal(trusted?"198.51.100.10":peer,result.Remote);Assert.Equal("pilot.example",result.Host);
 }
 private sealed record ProxyResult(string Scheme,string Remote,string Host);
 [Theory]
 [InlineData("*")]
 [InlineData("0.0.0.0")]
 [InlineData("::")]
 [InlineData("10.0.0.0/8")]
 [InlineData("proxy.example")]
 public void Invalid_or_unbounded_proxy_configuration_is_rejected(string value)=>Assert.Throws<InvalidOperationException>(()=>ProxyTrust.Configure(Configuration(value)));
 [Fact]
 public void Forwarding_is_opt_in_and_empty_enabled_configuration_is_rejected()
 {
  Assert.Null(ProxyTrust.Configure(new ConfigurationBuilder().Build()));
  Assert.Throws<InvalidOperationException>(()=>ProxyTrust.Configure(Configuration()));
 }
}
