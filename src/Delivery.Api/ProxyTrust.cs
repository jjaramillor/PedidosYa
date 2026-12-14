using System.Net;
using Microsoft.AspNetCore.HttpOverrides;
namespace Delivery.Api;

public static class ProxyTrust
{
 public static ForwardedHeadersOptions? Configure(IConfiguration configuration)
 {
  if(!configuration.GetValue<bool>("Forwarding:Enabled"))return null;
  var values=configuration.GetSection("Forwarding:TrustedProxies").Get<string[]>()??[];
  if(values.Length is <1 or >16)throw new InvalidOperationException("Forwarding requires 1 to 16 explicit trusted proxy IP addresses.");
  var options=new ForwardedHeadersOptions{ForwardedHeaders=ForwardedHeaders.XForwardedFor|ForwardedHeaders.XForwardedProto,ForwardLimit=1,RequireHeaderSymmetry=true};
  options.KnownProxies.Clear();options.KnownIPNetworks.Clear();
  foreach(var value in values)
  {
   if(!IPAddress.TryParse(value,out var ip)||ip.Equals(IPAddress.Any)||ip.Equals(IPAddress.IPv6Any))throw new InvalidOperationException("Forwarding requires explicit valid proxy IP addresses, not hosts, ranges or wildcard addresses.");
   options.KnownProxies.Add(ip);
  }
  return options;
 }
}
