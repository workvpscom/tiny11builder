# tiny11 acceptance body: run inside the restored guest (qm guest exec) with $AcceptancePassword set by the
# caller (prepend `$AcceptancePassword='...';` to the script). Prints one compressed JSON object.
$ErrorActionPreference='Stop'
if([string]::IsNullOrEmpty($AcceptancePassword)){ throw 'AcceptancePassword must be set by the caller' }
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class NativeLogon {
[DllImport("advapi32.dll", SetLastError=true, CharSet=CharSet.Unicode)] public static extern bool LogonUser(string u,string d,string p,int t,int l,out IntPtr h);
[DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
}
'@
function Test-OwnLogon([string]$p) { $h=[IntPtr]::Zero; $ok=[NativeLogon]::LogonUser('Administrator',$env:COMPUTERNAME,$p,3,0,[ref]$h); $err=[Runtime.InteropServices.Marshal]::GetLastWin32Error(); if($h -ne [IntPtr]::Zero){[void][NativeLogon]::CloseHandle($h)}; @{Success=$ok;Win32Error=$err} }
$rdp=Get-CimInstance -Namespace root/cimv2/TerminalServices -ClassName Win32_TSGeneralSetting -Filter "TerminalName='RDP-tcp'"
$cert=Get-ChildItem Cert:\LocalMachine\'Remote Desktop' | Where-Object Thumbprint -eq $rdp.SSLCertificateSHA1Hash
$sha=[Security.Cryptography.SHA256]::Create()
$result=[ordered]@{
ComputerName=$env:COMPUTERNAME
OS=Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,BuildNumber,LastBootUpTime,LocalDateTime
SID500=Get-CimInstance Win32_UserAccount -Filter 'LocalAccount=True' | Where-Object SID -match '-500$' | Select-Object Name,SID,Disabled
OwnCredential=Test-OwnLogon $AcceptancePassword
WrongCredential=Test-OwnLogon ($AcceptancePassword+'Wrong!')
IP=Get-NetIPAddress -AddressFamily IPv4 | Select-Object InterfaceAlias,IPAddress,PrefixLength,AddressState
Routes=Get-NetRoute -AddressFamily IPv4 | Select-Object DestinationPrefix,NextHop,InterfaceAlias,RouteMetric
DNS=Get-DnsClientServerAddress -AddressFamily IPv4 | Select-Object InterfaceAlias,ServerAddresses
Disks=Get-Disk | Select-Object Number,FriendlyName,BusType,Size,IsBoot,IsSystem,HealthStatus,OperationalStatus
CPartition=Get-Partition -DriveLetter C | Select-Object DiskNumber,PartitionNumber,Size
CVolume=Get-Volume -DriveLetter C | Select-Object Size,SizeRemaining,HealthStatus
ScsiDrivers=Get-CimInstance Win32_PnPSignedDriver | Where-Object { $_.DeviceName -match 'SCSI|VirtIO' } | Select-Object DeviceName,DriverVersion,InfName,IsSigned
ScsiDevices=Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match 'SCSI|VirtIO' } | Select-Object Name,Status,ConfigManagerErrorCode,Service
VioScsi=Get-CimInstance Win32_SystemDriver -Filter "Name='vioscsi'" | Select-Object Name,State,StartMode,PathName
ModuleHash=Get-FileHash 'C:\Program Files\Cloudbase Solutions\Cloudbase-Init\Python\Lib\site-packages\tiny11_cloudbase.py' -Algorithm SHA256
AppliedState=Get-Content 'C:\ProgramData\Tiny11Template\day2-state\state.json' -Raw | ConvertFrom-Json
ScsiObservation=Get-Content 'C:\ProgramData\Tiny11Template\scsi-boot-driver-observation.json' -Raw | ConvertFrom-Json
Services=Get-CimInstance Win32_Service | Where-Object { $_.Name -match 'qemu|cloudbase|TermService' } | Select-Object Name,State,StartMode,PathName
RDPPolicy=Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' | Select-Object fDenyTSConnections
LockoutThreshold=[string](& net.exe accounts | Select-String '^Lockout threshold:\s+(.+)$').Matches[0].Groups[1].Value.Trim()
RDPListener=Get-NetTCPConnection -LocalPort 3389 -State Listen -ErrorAction SilentlyContinue | Select-Object LocalAddress,LocalPort,State
RDPFirewall=Get-NetFirewallRule -Name 'Tiny11TemplateRdp' -ErrorAction SilentlyContinue | Select-Object Name,@{n='Enabled';e={[string]$_.Enabled}},Direction,Action
RDPCertificateBinding=$rdp | Select-Object SSLCertificateSHA1Hash,SecurityLayer,UserAuthenticationRequired
WebView2Installed=[bool](Get-ChildItem 'C:\Program Files (x86)\Microsoft\EdgeWebView\Application\*\msedgewebview2.exe' -ErrorAction SilentlyContinue)
RDPCertificateSHA256=if($cert){[BitConverter]::ToString($sha.ComputeHash($cert.RawData)).Replace('-','')}
}
$result | ConvertTo-Json -Depth 12 -Compress
