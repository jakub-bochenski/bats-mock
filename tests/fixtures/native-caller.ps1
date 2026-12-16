# Synthetic native Windows calls. Arguments is a prequoted Windows command line;
# PowerShell 5.1's own native argument forwarding must not serialize these values.
param([string]$Program, [string]$Case)
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
# .NET Framework uses this encoding for redirected stdin and flushes its preamble
# during Process.Start, before even raw BaseStream writes.
[Console]::InputEncoding = $utf8
$cases = @{
    empty = @{ Line = ''; Values = @() }
    exact = @{ Line = 'C:\work\repo plain "" "two words"'; Values = @() }
    mixed = @{ Line = '"" plain "two words" "" C:\work\repo "C:\two words\repo\\" ""'; Values = @('', 'plain', 'two words', '', 'C:\work\repo', 'C:\two words\repo\', '') }
    # Windows argv parsing would yield a"b; MSYS2 startup instead yields a\b.
    quotes = @{ Line = 'a\"b'; Values = @('a\b') }
    streams = @{ Line = '"native arg"'; Values = @() }
}
$test = $cases[$Case]
if ($null -eq $test) { throw "Unknown synthetic case: $Case" }
# Explicit .exe lookup prevents PowerShell from selecting the plain Bash script.
$nativeName = $Program
if (-not $nativeName.EndsWith('.exe', [StringComparison]::OrdinalIgnoreCase)) {
    $nativeName += '.exe'
}
$executable = (Get-Command -Name $nativeName -CommandType Application -ErrorAction Stop).Source
$start = New-Object System.Diagnostics.ProcessStartInfo
$start.FileName = $executable
$start.Arguments = $test['Line']
$start.UseShellExecute = $false
$start.RedirectStandardInput = $true
$start.RedirectStandardOutput = $true
$start.RedirectStandardError = $true
$process = New-Object System.Diagnostics.Process
$process.StartInfo = $start
[void]$process.Start()
$stdout = New-Object System.IO.MemoryStream
$copy = $process.StandardOutput.BaseStream.CopyToAsync($stdout)
$stderr = $process.StandardError.ReadToEndAsync()
$wantedStatus = 0
$wantedError = ''
if ($Case -eq 'streams') {
    $wanted = $utf8.GetBytes("synthetic stdin`0`n")
    $process.StandardInput.BaseStream.Write($wanted, 0, $wanted.Length)
    $wantedStatus = 42
    $wantedError = 'synthetic stderr'
} else {
    $payload = ''
    foreach ($value in $test['Values']) { $payload += $value + "`0" }
    $wanted = $utf8.GetBytes($payload)
}
$process.StandardInput.Close()
$process.WaitForExit()
[void]$copy.GetAwaiter().GetResult()
$actualError = $stderr.GetAwaiter().GetResult()
$actual = $stdout.ToArray()
if ($process.ExitCode -ne $wantedStatus -or $actualError -cne $wantedError -or
    [Convert]::ToBase64String($actual) -cne [Convert]::ToBase64String($wanted)) {
    throw ('Native result: status={0}, stdout={1}, expected={2}, stderr={3}' -f
        $process.ExitCode, [BitConverter]::ToString($actual), [BitConverter]::ToString($wanted), $actualError)
}
$process.Dispose()
$stdout.Dispose()
