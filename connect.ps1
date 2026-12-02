# My AI Dashboard - PC connector (PowerShell, no exe)
# Users run:  irm https://khyeons0810-sketch.github.io/my-ai-dashboard/connect.ps1 | iex
# It only calls the official Claude Code / Codex that the user installed and logged in to.
# It never sees or stores passwords or login tokens.
# SOURCE FILE. Write comments in English and put Korean text only inside "double-quoted" strings:
# build_connect.ps1 turns every non-ASCII char into $([char]0x....) so connect.ps1 is pure ASCII
# (irm may decode the download with the wrong charset).
& {
$ErrorActionPreference = 'Stop'
$cfg = [hashtable]::Synchronized(@{})
$cfg.Port    = 8790
$cfg.Home    = 'https://khyeons0810-sketch.github.io/my-ai-dashboard/'
$cfg.Origins = @('https://khyeons0810-sketch.github.io')
if ($env:DASH_ORIGINS) { $cfg.Origins += ($env:DASH_ORIGINS -split ',' | ForEach-Object { $_.Trim().TrimEnd('/') } | Where-Object { $_ }) }
$data = if ($env:DASH_DATA) { $env:DASH_DATA } else { Join-Path $env:LOCALAPPDATA 'MyAIDashboard' }
$cfg.Settings = Join-Path $data 'settings.json'
$cfg.Work     = Join-Path $data 'work'
New-Item -ItemType Directory -Force $cfg.Work | Out-Null
$cfg.System = "$([char]0xB108)$([char]0xB294) $([char]0xAC1C)$([char]0xC778) $([char]0xB300)$([char]0xC2DC)$([char]0xBCF4)$([char]0xB4DC) $([char]0xC548)$([char]0xC758) AI $([char]0xB3C4)$([char]0xC6B0)$([char]0xBBF8)$([char]0xB2E4). $([char]0xD55C)$([char]0xAD6D)$([char]0xC5B4) $([char]0xC874)$([char]0xB313)$([char]0xB9D0)$([char]0xB85C), $([char]0xACB0)$([char]0xB860)$([char]0xBD80)$([char]0xD130) $([char]0xC9E7)$([char]0xAC8C) $([char]0xB2F5)$([char]0xD55C)$([char]0xB2E4). $([char]0xB3C4)$([char]0xAD6C)$([char]0x00B7)$([char]0xD30C)$([char]0xC77C)$([char]0x00B7)$([char]0xC778)$([char]0xD130)$([char]0xB137)$([char]0xC740) $([char]0xC4F8) $([char]0xC218) $([char]0xC5C6)$([char]0xC73C)$([char]0xB2C8) $([char]0xB3C4)$([char]0xAD6C) $([char]0xD638)$([char]0xCD9C) $([char]0xD749)$([char]0xB0B4)(XML$([char]0x00B7)$([char]0xD568)$([char]0xC218) $([char]0xD638)$([char]0xCD9C) $([char]0xD615)$([char]0xC2DD))$([char]0xB97C) $([char]0xC808)$([char]0xB300) $([char]0xC4F0)$([char]0xC9C0) $([char]0xB9D0)$([char]0xACE0) $([char]0xAE00)$([char]0xB85C)$([char]0xB9CC) $([char]0xB2F5)$([char]0xD55C)$([char]0xB2E4). $([char]0xC0AC)$([char]0xC6A9)$([char]0xC790) $([char]0xBA54)$([char]0xC2DC)$([char]0xC9C0)$([char]0xC5D0) $([char]0xC815)$([char]0xD574)$([char]0xC9C4) $([char]0xB2F5) $([char]0xD615)$([char]0xC2DD)(JSON $([char]0xB4F1))$([char]0xC774) $([char]0xC788)$([char]0xC73C)$([char]0xBA74) $([char]0xADF8) $([char]0xD615)$([char]0xC2DD)$([char]0xC744) $([char]0xC815)$([char]0xD655)$([char]0xD788) $([char]0xC9C0)$([char]0xD0A8)$([char]0xB2E4)."

# ---------- request handler (runs in a pool thread; must be self-contained) ----------
$handler = {
param($ctx, $cfg)
$ErrorActionPreference = 'Stop'
$req = $ctx.Request; $res = $ctx.Response
$utf8 = New-Object System.Text.UTF8Encoding $false

function Get-WebOrigin { $o = $req.Headers['Origin']; if ($o -and ($cfg.Origins -contains $o)) { $o } else { $null } }
function Add-Cors { $o = Get-WebOrigin; if ($o) { $res.AddHeader('Access-Control-Allow-Origin', $o); $res.AddHeader('Vary', 'Origin') } }
function Send-Json($code, $obj) {
  $b = $utf8.GetBytes(($obj | ConvertTo-Json -Compress -Depth 6))
  $res.StatusCode = $code; $res.ContentType = 'application/json; charset=utf-8'
  $res.AddHeader('Cache-Control', 'no-store'); Add-Cors
  $res.ContentLength64 = $b.Length; $res.OutputStream.Write($b, 0, $b.Length); $res.Close()
}
function Test-Host { @("127.0.0.1:$($cfg.Port)", "localhost:$($cfg.Port)") -contains $req.Headers['Host'] }
function Test-Local {
  $o = $req.Headers['Origin']
  $originOk = (-not $o) -or ($o -eq "http://127.0.0.1:$($cfg.Port)") -or (Get-WebOrigin)
  (Test-Host) -and $originOk -and ($req.Headers['X-Dash'] -eq '1')
}

function Find-Claude {
  $c = Get-Command claude -ErrorAction SilentlyContinue | Select-Object -First 1
  foreach ($p in @($(if ($c) { $c.Source }), "$env:USERPROFILE\.local\bin\claude.exe", "$env:APPDATA\npm\claude.cmd")) { if ($p -and (Test-Path $p -PathType Leaf)) { return $p } }
  $null
}
function Find-Codex {
  $c = Get-Command codex -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c -and (Test-Path $c.Source -PathType Leaf)) { return $c.Source }
  $x = Get-ChildItem "$env:LOCALAPPDATA\OpenAI\Codex\bin\*\codex.exe" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($x) { return $x.FullName }
  $p = "$env:APPDATA\npm\codex.cmd"; if (Test-Path $p) { return $p }
  $null
}
function Format-Arg([string]$s) {
  if ($s -eq '') { return '""' }
  if ($s -notmatch '[\s"]') { return $s }
  '"' + (($s -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"'
}
function Start-Cli($exe, [string[]]$argv, $stdin) {
  $si = New-Object System.Diagnostics.ProcessStartInfo
  $si.FileName = $exe; $si.Arguments = ($argv | ForEach-Object { Format-Arg $_ }) -join ' '
  $si.UseShellExecute = $false; $si.CreateNoWindow = $true; $si.WorkingDirectory = $cfg.Work
  $si.RedirectStandardInput = $true; $si.RedirectStandardOutput = $true; $si.RedirectStandardError = $true
  $si.StandardOutputEncoding = $utf8; $si.StandardErrorEncoding = $utf8
  $p = [System.Diagnostics.Process]::Start($si)
  $errTask = $p.StandardError.ReadToEndAsync()
  if ($stdin) { $b = $utf8.GetBytes($stdin); $p.StandardInput.BaseStream.Write($b, 0, $b.Length) }
  $p.StandardInput.Close()
  @{ P = $p; Err = $errTask }
}
function Wait-Cli($h, $sec) {
  $out = $h.P.StandardOutput.ReadToEndAsync()
  if (-not $h.P.WaitForExit($sec * 1000)) { try { $h.P.Kill() } catch {}; return @{ Code = -1; Out = ''; Err = "$([char]0xC2DC)$([char]0xAC04) $([char]0xCD08)$([char]0xACFC)" } }
  $h.P.WaitForExit()
  @{ Code = $h.P.ExitCode; Out = $out.Result; Err = $h.Err.Result }
}
function Read-Settings { try { Get-Content $cfg.Settings -Raw -Encoding UTF8 | ConvertFrom-Json } catch { [pscustomobject]@{ tested = [pscustomobject]@{} } } }
function Save-Tested($ai) {
  $s = Read-Settings; if (-not $s.tested) { $s | Add-Member tested ([pscustomobject]@{}) -Force }
  $s.tested | Add-Member $ai (Get-Date -Format 'yyyy-MM-dd HH:mm') -Force
  [IO.File]::WriteAllText($cfg.Settings, ($s | ConvertTo-Json -Depth 5), $utf8)
}
$install = @{
  claude = @{ cmd = 'irm https://claude.ai/install.ps1 | iex'; page = 'https://code.claude.com/docs/en/setup' }
  gpt    = @{ cmd = 'npm install -g @openai/codex'; page = 'https://developers.openai.com/codex/cli' }
}
$claudeIso = @('--safe-mode', '--tools', '', '--strict-mcp-config', '--no-session-persistence', '--system-prompt', $cfg.System)
$codexIso  = @('--json', '--skip-git-repo-check', '--ephemeral', '--ignore-user-config', '--ignore-rules', '-c', 'sandbox_mode="read-only"', '-c', 'approval_policy="never"')

function Get-Status {
  $ce = Find-Claude; $xe = Find-Codex
  $hc = if ($ce) { Start-Cli $ce @('auth', 'status') $null }
  $hx = if ($xe) { Start-Cli $xe @('login', 'status') $null }
  $st = @{}
  if (-not $ce) { $st.claude = @{ state = 'missing' } } else {
    $r = Wait-Cli $hc 20
    try {
      $j = $r.Out.Substring($r.Out.IndexOf('{')) | ConvertFrom-Json
      if (-not $j.loggedIn) { $st.claude = @{ state = 'login' } }
      else { $how = if ($j.authMethod -eq 'claude.ai') { "$([char]0xAD6C)$([char]0xB3C5)($(if ($j.subscriptionType) { $j.subscriptionType } else { '?' }))" } else { "API $([char]0xD0A4)" }; $st.claude = @{ state = 'ok'; how = $how } }
    } catch { $st.claude = @{ state = 'unknown' } }
  }
  if (-not $xe) { $st.gpt = @{ state = 'missing' } } else {
    $r = Wait-Cli $hx 20; $t = ($r.Out + $r.Err).ToLower()
    if ($r.Code -eq 0 -and $t.Contains('logged in')) { $st.gpt = @{ state = 'ok'; how = $(if ($t.Contains('api key')) { "API $([char]0xD0A4)" } else { "ChatGPT $([char]0xAD6C)$([char]0xB3C5)" }) } }
    else { $st.gpt = @{ state = 'login' } }
  }
  $tested = (Read-Settings).tested
  foreach ($k in 'claude', 'gpt') {
    $st[$k].use = $true; $st[$k].tested = $(if ($tested) { $tested.$k } else { $null })
    $st[$k].install = $install[$k]; $st[$k].ready = ($st[$k].state -eq 'ok')
  }
  @{ onboarded = $false; ai = $st }
}

# Runs the AI. $emit (scriptblock) gets each new piece of text; returns @{ text; error }.
function Invoke-AI($ai, $prompt, $emit) {
  if ($ai -eq 'claude') {
    $exe = Find-Claude; if (-not $exe) { return @{ text = ''; error = "Claude Code$([char]0xAC00) $([char]0xC124)$([char]0xCE58)$([char]0xB3FC) $([char]0xC788)$([char]0xC9C0) $([char]0xC54A)$([char]0xC544)$([char]0xC694)." } }
    $h = Start-Cli $exe (@('-p', '--output-format', 'stream-json', '--verbose', '--include-partial-messages') + $claudeIso) $prompt
  } else {
    $exe = Find-Codex; if (-not $exe) { return @{ text = ''; error = "Codex$([char]0xAC00) $([char]0xC124)$([char]0xCE58)$([char]0xB3FC) $([char]0xC788)$([char]0xC9C0) $([char]0xC54A)$([char]0xC544)$([char]0xC694)." } }
    $h = Start-Cli $exe (@('exec') + $codexIso + @('-')) $prompt
  }
  $p = $h.P; $text = ''; $err = $null; $seen = @{}
  $deadline = (Get-Date).AddMinutes(5)
  try {
    while ($true) {
      $t = $p.StandardOutput.ReadLineAsync()
      $ms = [int](($deadline - (Get-Date)).TotalMilliseconds)
      if ($ms -le 0 -or -not $t.Wait($ms)) { try { $p.Kill() } catch {}; $err = "5$([char]0xBD84)$([char]0xC774) $([char]0xB118)$([char]0xC5B4) $([char]0xBA48)$([char]0xCDC4)$([char]0xC5B4)$([char]0xC694)."; break }
      $line = $t.Result; if ($null -eq $line) { break }
      try { $ev = $line | ConvertFrom-Json } catch { continue }
      if ($ai -eq 'claude') {
        if ($ev.type -eq 'stream_event' -and $ev.event.type -eq 'content_block_delta' -and $ev.event.delta.type -eq 'text_delta') {
          $v = [string]$ev.event.delta.text; $text += $v; & $emit $v
        } elseif ($ev.type -eq 'result') {
          if ($ev.is_error) { $err = $(if ($ev.result) { [string]$ev.result } else { "Claude $([char]0xC624)$([char]0xB958)" }) }
          elseif (-not $text -and $ev.result) { $text = [string]$ev.result; & $emit $text }
        }
      } else {
        $type = [string]$ev.type
        if ($type.StartsWith('item.')) {
          $it = $ev.item; $itype = if ($it.type) { $it.type } else { $it.item_type }
          if ($itype -eq 'agent_message' -or $itype -eq 'assistant_message') {
            $iid = [string]$it.id; $cur = [string]$it.text
            if (-not $seen.ContainsKey($iid)) { $seen[$iid] = ''; if ($text -and $cur) { $text += "`n`n"; & $emit "`n`n" } }
            $prev = $seen[$iid]
            if ($cur.StartsWith($prev) -and $cur.Length -gt $prev.Length) { $d = $cur.Substring($prev.Length); $text += $d; $seen[$iid] = $cur; & $emit $d }
          }
        } elseif ($type -eq 'turn.failed' -or $type -eq 'error') {
          $err = $(if ($ev.error.message) { [string]$ev.error.message } elseif ($ev.message) { [string]$ev.message } else { "GPT $([char]0xC624)$([char]0xB958)" })
        }
      }
    }
  } catch { try { $p.Kill() } catch {}; throw }
  $p.WaitForExit(5000) | Out-Null
  if ($text) { $err = $null }
  elseif (-not $err) { $e = ''; try { $e = $h.Err.Result.Trim() } catch {}; $err = $(if ($e) { $e.Substring([Math]::Max(0, $e.Length - 400)) } else { "$([char]0xC885)$([char]0xB8CC) $([char]0xCF54)$([char]0xB4DC) $($p.ExitCode)" }) }
  @{ text = $text; error = $err }
}

try {
  $path = $req.Url.AbsolutePath
  if ($req.HttpMethod -eq 'OPTIONS') {
    $o = Get-WebOrigin
    if (-not ($o -and (Test-Host))) { return Send-Json 403 @{ error = 'forbidden' } }
    $res.StatusCode = 204
    $res.AddHeader('Access-Control-Allow-Origin', $o); $res.AddHeader('Vary', 'Origin')
    $res.AddHeader('Access-Control-Allow-Methods', 'GET, POST'); $res.AddHeader('Access-Control-Allow-Headers', 'X-Dash, Content-Type')
    $res.AddHeader('Access-Control-Max-Age', '600')
    if ($req.Headers['Access-Control-Request-Private-Network'] -eq 'true') { $res.AddHeader('Access-Control-Allow-Private-Network', 'true') }
    $res.Close(); return
  }
  if ($req.HttpMethod -eq 'GET' -and ($path -eq '/' -or $path -eq '/index.html')) { $res.Redirect($cfg.Home); $res.Close(); return }
  if (-not (Test-Local)) { return Send-Json 403 @{ error = 'forbidden' } }
  if ($req.HttpMethod -eq 'GET' -and $path -eq '/api/status') { return Send-Json 200 (Get-Status) }
  if ($req.HttpMethod -ne 'POST') { return Send-Json 404 @{ error = 'not found' } }
  $body = (New-Object IO.StreamReader($req.InputStream, $utf8)).ReadToEnd()
  try { $q = if ($body) { $body | ConvertFrom-Json } else { [pscustomobject]@{} } } catch { return Send-Json 400 @{ error = 'bad json' } }
  $ai = [string]$q.ai
  if ($ai -ne 'claude' -and $ai -ne 'gpt') { return Send-Json 400 @{ error = "ai $([char]0xB294) claude $([char]0xB610)$([char]0xB294) gpt" } }
  switch ($path) {
    '/api/test' {
      $sw = [Diagnostics.Stopwatch]::StartNew()
      $r = Invoke-AI $ai "$([char]0xC5F0)$([char]0xACB0) $([char]0xC2DC)$([char]0xD5D8)$([char]0xC785)$([char]0xB2C8)$([char]0xB2E4). $([char]0xB2E4)$([char]0xB978) $([char]0xB9D0) $([char]0xC5C6)$([char]0xC774) '$([char]0xC5F0)$([char]0xACB0) $([char]0xC644)$([char]0xB8CC)' $([char]0xB124) $([char]0xAE00)$([char]0xC790)$([char]0xB9CC) $([char]0xB2F5)$([char]0xD558)$([char]0xC138)$([char]0xC694)." { param($v) }
      if (-not $r.error) { Save-Tested $ai }
      $reply = $r.text.Trim(); if ($reply.Length -gt 80) { $reply = $reply.Substring(0, 80) }
      return Send-Json 200 @{ ok = (-not $r.error); reply = $reply; error = $r.error; sec = [Math]::Round($sw.Elapsed.TotalSeconds, 1) }
    }
    '/api/stream' {
      $prompt = ([string]$q.prompt).Trim()
      $res.StatusCode = 200; $res.ContentType = 'application/x-ndjson; charset=utf-8'
      $res.AddHeader('Cache-Control', 'no-store'); Add-Cors; $res.SendChunked = $true
      $out = $res.OutputStream
      $emitEv = { param($ev) $b = $utf8.GetBytes(($ev | ConvertTo-Json -Compress) + "`n"); $out.Write($b, 0, $b.Length); $out.Flush() }
      try {
        if (-not $prompt) { & $emitEv @{ t = 'error'; v = "$([char]0xC9C8)$([char]0xBB38)$([char]0xC774) $([char]0xBE44)$([char]0xC5C8)$([char]0xC2B5)$([char]0xB2C8)$([char]0xB2E4)" } }
        else {
          $r = Invoke-AI $ai $prompt { param($v) & $emitEv @{ t = 'delta'; v = $v } }
          if ($r.error) { & $emitEv @{ t = 'error'; v = $r.error } } else { & $emitEv @{ t = 'done'; text = $r.text } }
        }
      } catch {}   # the page went away
      try { $res.Close() } catch {}
      return
    }
    '/api/login' {
      $exe = if ($ai -eq 'claude') { Find-Claude } else { Find-Codex }
      if (-not $exe) { return Send-Json 200 @{ error = "$([char]0xBA3C)$([char]0xC800) $([char]0xC124)$([char]0xCE58)$([char]0xD574) $([char]0xC8FC)$([char]0xC138)$([char]0xC694)." } }
      $sub = if ($ai -eq 'claude') { 'auth login' } else { 'login' }
      $title = if ($ai -eq 'claude') { "Claude $([char]0xB85C)$([char]0xADF8)$([char]0xC778)" } else { "GPT(Codex) $([char]0xB85C)$([char]0xADF8)$([char]0xC778)" }
      Start-Process cmd -ArgumentList '/c', "title $title & `"$exe`" $sub & echo. & echo $([char]0xB85C)$([char]0xADF8)$([char]0xC778)$([char]0xC774) $([char]0xB05D)$([char]0xB0AC)$([char]0xC73C)$([char]0xBA74) $([char]0xC774) $([char]0xCC3D)$([char]0xC744) $([char]0xB2EB)$([char]0xACE0) $([char]0xB300)$([char]0xC2DC)$([char]0xBCF4)$([char]0xB4DC)$([char]0xC5D0)$([char]0xC11C) [$([char]0xB2E4)$([char]0xC2DC) $([char]0xD655)$([char]0xC778)]$([char]0xC744) $([char]0xB204)$([char]0xB974)$([char]0xC138)$([char]0xC694). & pause" -WorkingDirectory $cfg.Work
      return Send-Json 200 @{ error = $null }
    }
    '/api/install' {
      $cmd = $install[$ai].cmd
      Start-Process powershell -ArgumentList '-NoExit', '-NoProfile', '-Command', "Write-Host '$([char]0xACF5)$([char]0xC2DD) $([char]0xC124)$([char]0xCE58) $([char]0xBA85)$([char]0xB839)$([char]0xC744) $([char]0xC2E4)$([char]0xD589)$([char]0xD569)$([char]0xB2C8)$([char]0xB2E4): $cmd'; $cmd; Write-Host '$([char]0xB05D)$([char]0xB098)$([char]0xBA74) $([char]0xC774) $([char]0xCC3D)$([char]0xC744) $([char]0xB2EB)$([char]0xACE0) $([char]0xB300)$([char]0xC2DC)$([char]0xBCF4)$([char]0xB4DC)$([char]0xC5D0)$([char]0xC11C) [$([char]0xB2E4)$([char]0xC2DC) $([char]0xD655)$([char]0xC778)]$([char]0xC744) $([char]0xB204)$([char]0xB974)$([char]0xC138)$([char]0xC694).'" -WorkingDirectory $cfg.Work
      return Send-Json 200 @{ ok = $true }
    }
    default { return Send-Json 404 @{ error = 'not found' } }
  }
} catch {
  try { Send-Json 500 @{ error = [string]$_ } } catch {}
}
}

# ---------- main ----------
$host.UI.RawUI.WindowTitle = "$([char]0xB0B4) AI $([char]0xB300)$([char]0xC2DC)$([char]0xBCF4)$([char]0xB4DC) $([char]0xC5F0)$([char]0xACB0) $([char]0xD504)$([char]0xB85C)$([char]0xADF8)$([char]0xB7A8) - $([char]0xC774) $([char]0xCC3D)$([char]0xC744) $([char]0xB2EB)$([char]0xC73C)$([char]0xBA74) $([char]0xAEBC)$([char]0xC9D1)$([char]0xB2C8)$([char]0xB2E4)"
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$($cfg.Port)/")
try { $listener.Start() } catch {
  Write-Host ""
  Write-Host "$([char]0xC5F0)$([char]0xACB0) $([char]0xD504)$([char]0xB85C)$([char]0xADF8)$([char]0xB7A8)$([char]0xC774) $([char]0xC774)$([char]0xBBF8) $([char]0xCF1C)$([char]0xC838) $([char]0xC788)$([char]0xC5B4)$([char]0xC694). ($([char]0xB610)$([char]0xB294) $($cfg.Port) $([char]0xD3EC)$([char]0xD2B8)$([char]0xB97C) $([char]0xB2E4)$([char]0xB978) $([char]0xD504)$([char]0xB85C)$([char]0xADF8)$([char]0xB7A8)$([char]0xC774) $([char]0xC4F0)$([char]0xACE0) $([char]0xC788)$([char]0xC5B4)$([char]0xC694))" -ForegroundColor Yellow
  Write-Host "$([char]0xD648)$([char]0xD398)$([char]0xC774)$([char]0xC9C0): $($cfg.Home)"
  if (-not $env:DASH_NO_BROWSER) { Start-Process $cfg.Home }
  return
}
$pool = [runspacefactory]::CreateRunspacePool(1, 8); $pool.Open()
$jobs = New-Object System.Collections.ArrayList
Write-Host ""
Write-Host "  $([char]0xB0B4) AI $([char]0xB300)$([char]0xC2DC)$([char]0xBCF4)$([char]0xB4DC) $([char]0xC5F0)$([char]0xACB0) $([char]0xD504)$([char]0xB85C)$([char]0xADF8)$([char]0xB7A8)$([char]0xC774) $([char]0xCF1C)$([char]0xC84C)$([char]0xC5B4)$([char]0xC694)." -ForegroundColor Green
Write-Host "  $([char]0xD648)$([char]0xD398)$([char]0xC774)$([char]0xC9C0): $($cfg.Home)"
Write-Host "  $([char]0xC774) PC$([char]0xC758) $([char]0xACF5)$([char]0xC2DD) Claude Code$([char]0x00B7)Codex$([char]0xB97C) $([char]0xD648)$([char]0xD398)$([char]0xC774)$([char]0xC9C0)$([char]0xC5D0)$([char]0xC11C) $([char]0xC4F8) $([char]0xC218) $([char]0xC788)$([char]0xAC8C) $([char]0xC774)$([char]0xC5B4) $([char]0xC918)$([char]0xC694)."
Write-Host "  $([char]0xBE44)$([char]0xBC00)$([char]0xBC88)$([char]0xD638)$([char]0x00B7)$([char]0xB85C)$([char]0xADF8)$([char]0xC778) $([char]0xC815)$([char]0xBCF4)$([char]0xB294) $([char]0xBCF4)$([char]0xC9C0)$([char]0xB3C4) $([char]0xC800)$([char]0xC7A5)$([char]0xD558)$([char]0xC9C0)$([char]0xB3C4) $([char]0xC54A)$([char]0xC544)$([char]0xC694)."
Write-Host "  $([char]0xC774) $([char]0xCC3D)$([char]0xC744) $([char]0xB2EB)$([char]0xC73C)$([char]0xBA74) $([char]0xAEBC)$([char]0xC838)$([char]0xC694). ($([char]0xCD5C)$([char]0xC18C)$([char]0xD654)$([char]0xD574) $([char]0xB450)$([char]0xC138)$([char]0xC694) $([char]0x00B7) $([char]0xB044)$([char]0xB824)$([char]0xBA74) Ctrl+C)" -ForegroundColor Yellow
Write-Host ""
if (-not $env:DASH_NO_BROWSER) { Start-Process $cfg.Home }
try {
  while ($listener.IsListening) {
    $wait = $listener.GetContextAsync()
    while (-not $wait.Wait(500)) {
      for ($i = $jobs.Count - 1; $i -ge 0; $i--) { if ($jobs[$i].H.IsCompleted) { try { $jobs[$i].PS.EndInvoke($jobs[$i].H) } catch {}; $jobs[$i].PS.Dispose(); $jobs.RemoveAt($i) } }
    }
    $ps = [powershell]::Create(); $ps.RunspacePool = $pool
    [void]$ps.AddScript($handler.ToString()).AddArgument($wait.Result).AddArgument($cfg)
    [void]$jobs.Add(@{ PS = $ps; H = $ps.BeginInvoke() })
  }
} finally {
  $listener.Stop(); $listener.Close(); $pool.Close()
  Write-Host "$([char]0xC5F0)$([char]0xACB0) $([char]0xD504)$([char]0xB85C)$([char]0xADF8)$([char]0xB7A8)$([char]0xC744) $([char]0xAED0)$([char]0xC5B4)$([char]0xC694)."
}
}
