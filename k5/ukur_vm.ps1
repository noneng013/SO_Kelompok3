# ukur_vm.ps1 - waktu start VM gateway sampai MQTT dan dashboard siap (K-5)
# pemakaian: .\ukur_vm.ps1 -Vm "nama-vm" -Ulang 5   (VM harus poweroff)
param([string]$Vm = "srv-iot-250660121043", [int]$Ulang = 5,
      [int]$PortMqtt = 1883, [int]$PortHttp = 8080,
      [int]$Batas = 180)
$vbm = "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"
$connect = [byte[]](0x10,0x0E,0,4,0x4D,0x51,0x54,0x54,4,2,0,60,0,2,
                    0x6B,0x35)
function Mqtt-Siap([int]$port) {
  try {
    $c = New-Object Net.Sockets.TcpClient
    $c.Connect("127.0.0.1", $port)
    $s = $c.GetStream(); $s.ReadTimeout = 1000
    $s.Write($connect, 0, $connect.Length)
    $buf = New-Object byte[] 4
    $n = $s.Read($buf, 0, 4)
    $c.Close()
    return ($n -ge 2 -and $buf[0] -eq 0x20 -and $buf[1] -eq 0x02)
  } catch { return $false }
}
function Http-Siap([int]$port) {
  try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:$port/healthz" `
         -UseBasicParsing -TimeoutSec 1
    return ($r.StatusCode -eq 200)
  } catch { return $false }
}
function Status-Vm {
  $m = & $vbm showvminfo $Vm --machinereadable |
       Select-String '^VMState="(.+)"'
  return $m.Matches[0].Groups[1].Value
}
$hasil = @()
for ($i = 1; $i -le $Ulang; $i++) {
  if ((Status-Vm) -ne "poweroff") { Write-Host "VM harus poweroff"; break }
  $sw = [Diagnostics.Stopwatch]::StartNew()
  & $vbm startvm $Vm --type headless | Out-Null
  $siap = $false
  while ($sw.Elapsed.TotalSeconds -lt $Batas) {
    if ((Mqtt-Siap $PortMqtt) -and (Http-Siap $PortHttp)) {
      $siap = $true; break
    }
    Start-Sleep -Milliseconds 200
  }
  $detik = [math]::Round($sw.Elapsed.TotalSeconds, 2)
  Start-Sleep -Seconds 10
  $proses = Get-Process | Where-Object {
    $_.ProcessName -match 'VirtualBoxVM|VBoxHeadless' }
  $jml = ($proses | Measure-Object WorkingSet64 -Sum).Sum
  $mib = [math]::Round($jml / 1MB, 0)
  $hasil += [pscustomobject]@{ Ulangan = $i; Siap = $siap
                               DetikSiap = $detik; HostMiB = $mib }
  if ($i -lt $Ulang) {
    & $vbm controlvm $Vm acpipowerbutton
    for ($k = 0; $k -lt 60 -and (Status-Vm) -ne "poweroff"; $k++) {
      Start-Sleep -Seconds 1
    }
    if ((Status-Vm) -ne "poweroff") {
      & $vbm controlvm $Vm poweroff; Start-Sleep -Seconds 3
    }
    Start-Sleep -Seconds 5
  }
}
$hasil | Format-Table -AutoSize
$hasil | Export-Csv -Path hasil_vm.csv -NoTypeInformation
$ok = $hasil | Where-Object { $_.Siap }
$rata = ($ok | Measure-Object DetikSiap -Average).Average
Write-Host ("Rata-rata waktu siap: {0:N2} detik" -f $rata)
