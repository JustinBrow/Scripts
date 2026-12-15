function Get-RDGatewayConnections {
   param (
      [string]$ConnectionBroker
   )

$TransportProtocol = @{[UInt32]1 = 'HTTP'; [UInt32]2 = 'UDP'}
Get-CimInstance -ClassName Win32_TSGatewayConnection -Namespace root\cimv2\TerminalServices -CimSession $ConnectionBroker |
   select @{label = 'Connection ID'; expression = {$_.ConnectionKey}},
          @{label = 'User ID'; expression = {$_.UserName}},
          @{label = 'User Name'; expression = {$_.FullUserName}},
          @{label = 'Connected On'; expression = {[System.DateTime]::ParseExact($_.ConnectedTime.Split('.')[0], 'yyyyMMddHHmmss', [CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AssumeUniversal)}},
          @{label = 'Connection Duration'; expression = {[TimeSpan]::ParseExact($_.ConnectionDuration.Substring(6, 8), 'ddhhmmss', [CultureInfo]::InvariantCulture)}},
          @{label = 'Idle Time'; expression = {[TimeSpan]::ParseExact($_.IdleTime.Substring(6, 8), 'ddhhmmss', [CultureInfo]::InvariantCulture)}},
          @{label = 'Target Computer'; expression = {try {(Resolve-DnsName $_.ConnectedResource -ErrorAction Stop).NameHost} catch {$_.ConnectedResource}}},
          @{label = 'Client IP Address'; expression = {$_.ClientAddress}},
          @{label = 'Target Port'; expression = {$_.ConnectedPort}},
          @{label = 'Transport'; expression = {$TransportProtocol[$_.TransportProtocol]}}
          <#ProtocolName,
          TunnelId,
          ChannelId#>
}
