<#
.SYNOPSIS
  After connecting with FortiClient: show the VPN IP, the routes pushed through the tunnel,
  DNS settings, and test reachability of internal hosts/ports.

.EXAMPLE
  .\Test-FortiVpnClient.ps1 -Targets 192.168.50.10:445,fileserver.contoso.local:445
#>
param([string[]] $Targets = @())

$vpn = Get-NetAdapter | Where-Object { $_.InterfaceDescription -match 'Fortinet|FortiClient' -and $_.Status -eq 'Up' }
if (-not $vpn) { Write-Warning 'No connected FortiClient adapter found.'; return }

'== VPN adapter =='
Get-NetIPAddress -InterfaceIndex $vpn.ifIndex -AddressFamily IPv4 | Select-Object IPAddress, PrefixLength | Format-Table

'== Routes via the VPN (split tunnel) =='
Get-NetRoute -InterfaceIndex $vpn.ifIndex -AddressFamily IPv4 | Where-Object DestinationPrefix -ne '255.255.255.255/32' |
    Select-Object DestinationPrefix, NextHop, RouteMetric | Format-Table

'== DNS on the VPN adapter =='
(Get-DnsClientServerAddress -InterfaceIndex $vpn.ifIndex -AddressFamily IPv4).ServerAddresses

foreach ($t in $Targets) {
    $h, $p = $t.Split(':')
    $r = Test-NetConnection $h -Port $p -WarningAction SilentlyContinue
    [pscustomobject]@{ Target = $t; Resolved = $r.RemoteAddress; Reachable = $r.TcpTestSucceeded } | Format-Table
}
