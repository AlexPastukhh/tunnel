#requires -Version 5.1
# Pure membership cases, no Windows or Docker effects.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'FortisQwenMcpPolicy.ps1')
$owner = 'S-1-5-21-1-2-3-1001'
$user = 'S-1-5-21-1-2-3-1010'
$group = 'S-1-5-21-1-2-3-2000'
$member = [pscustomobject]@{ObjectClass='User';SID=[pscustomobject]@{Value=$user}}
$nested = [pscustomobject]@{ObjectClass='Group';SID=[pscustomobject]@{Value='S-1-5-21-1-2-3-2001'}}
function Assert-Case([bool]$Expected,[bool]$Actual,[string]$Label) {
    if ($Expected -ne $Actual) { throw ('ADMISSION_CASE_FAILED=' + $Label) }
}
Assert-Case $true (Test-FortisQwenDirectGroupAdmission $owner $user $group $true @($member)) 'direct-enabled'
Assert-Case $false (Test-FortisQwenDirectGroupAdmission $owner $user $group $false @($member)) 'stale-grant-token'
Assert-Case $false (Test-FortisQwenDirectGroupAdmission $owner $user $group $true @()) 'removed-member'
Assert-Case $true (Test-FortisQwenDirectGroupAdmission $owner $user $group $true @([pscustomobject]@{ObjectClass='Localized';SID=[pscustomobject]@{Value=$user}})) 'localized-member'
Assert-Case $false (Test-FortisQwenDirectGroupAdmission $owner $user $group $true @($nested)) 'nested'
Assert-Case $false (Test-FortisQwenDirectGroupAdmission $owner $user 'S-1-5-21-9-9-9-2000' $true @($member)) 'foreign-group'
Assert-Case $false (Test-FortisQwenDirectGroupAdmission $owner 'S-1-5-21-9-9-9-1010' $group $true @($member)) 'foreign-user'
Assert-Case $false (Test-FortisQwenDirectGroupAdmission $owner $user $group $true @($member,$member)) 'duplicate'
Write-Output 'QWEN_DIRECT_ADMISSION_CASES=PASS'
