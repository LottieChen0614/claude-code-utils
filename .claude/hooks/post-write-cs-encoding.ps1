#Requires -Version 5.1
<#
.SYNOPSIS
    Claude Code PostToolUse Hook — Write 工具寫入 .cs 檔後，自動補上 UTF-8 with BOM。
.DESCRIPTION
    當 Claude Code 的 Write 工具執行完畢（PostToolUse）後觸發。
    從 stdin 讀取 JSON payload，取出 tool_input.file_path。
    若副檔名為 .cs 且缺少 UTF-8 BOM（EF BB BF），自動補上。
    hook 必須輸出 {"continue":true} 並以 exit 0 結束，否則 Claude Code 會視為錯誤。
.NOTES
    輸入：Claude Code 透過 stdin 傳入 JSON，結構如下：
          { "tool_name": "Write", "tool_input": { "file_path": "...", "content": "..." }, ... }
    輸出：stdout 輸出 {"continue":true}，exit 0 讓 Claude 繼續執行
#>

$ErrorActionPreference = 'SilentlyContinue'

# ── Debug 開關：設為 $true 時會將觸發紀錄寫入 .debug.log ─────────────────
$bDebug = $false

# ── 處理中文路徑：強制將 Console 輸入輸出編碼設為 UTF-8 ──────────────────
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
$OutputEncoding           = [System.Text.Encoding]::UTF8

# ── 讀取 stdin（PostToolUse hook 傳入 JSON）──────────────────────────────
$sRawInput = [Console]::In.ReadToEnd()

# ── Debug log ─────────────────────────────────────────────────────────────
if ($bDebug) {
    $sLogPath   = Join-Path $PSScriptRoot 'post-write-cs-encoding.debug.log'
    $sTimestamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    Add-Content -Path $sLogPath -Value "[$sTimestamp] stdin: $sRawInput" -Encoding UTF8
}

# ── 解析 JSON，取出 file_path ─────────────────────────────────────────────
$oPayload  = $null
$sFilePath = $null
try {
    $oPayload  = $sRawInput | ConvertFrom-Json -ErrorAction Stop
    $sFilePath = $oPayload.tool_input.file_path
} catch {}

# 解析失敗或沒有 file_path，直接放行
if ([string]::IsNullOrEmpty($sFilePath)) {
    Write-Output '{"continue":true}'
    exit 0
}

# ── 只處理 .cs 檔 ─────────────────────────────────────────────────────────
if ($sFilePath -notmatch '\.cs$') {
    Write-Output '{"continue":true}'
    exit 0
}

# ── 確認檔案存在 ──────────────────────────────────────────────────────────
if (-not (Test-Path $sFilePath -PathType Leaf)) {
    if ($bDebug) {
        Add-Content -Path $sLogPath -Value "[$sTimestamp] not found: $sFilePath" -Encoding UTF8
    }
    Write-Output '{"continue":true}'
    exit 0
}

# ── 讀取全部 bytes，判斷是否已有 UTF-8 BOM（EF BB BF）────────────────────
[byte[]]$lBytes = [System.IO.File]::ReadAllBytes($sFilePath)

$bHasBOM = ($lBytes.Length -ge 3) -and
           ($lBytes[0] -eq 0xEF) -and ($lBytes[1] -eq 0xBB) -and ($lBytes[2] -eq 0xBF)

if (-not $bHasBOM) {
    $oUTF8WithBOM = New-Object System.Text.UTF8Encoding $true
    $sContent     = [System.Text.Encoding]::UTF8.GetString($lBytes)
    [System.IO.File]::WriteAllText($sFilePath, $sContent, $oUTF8WithBOM)

    if ($bDebug) {
        Add-Content -Path $sLogPath -Value "[$sTimestamp] BOM added: $sFilePath" -Encoding UTF8
    }
}

# ── 回傳成功，讓 Claude 繼續後續流程 ─────────────────────────────────────
Write-Output '{"continue":true}'
exit 0
