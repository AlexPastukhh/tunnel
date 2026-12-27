#requires -Version 5.1
# Qwen-only admission. Load the reviewed shared Guard first; do not broaden it.
# Direct Docker engine permissions are a separate trust decision.
function Test-FortisQwenDirectGroupAdmission {
    param([string]$OwnerSid, [string]$UserSid, [string]$GroupSid,
          [bool]$EnabledTokenGroup, [object[]]$Members)
    $machineSid = $OwnerSid.Substring(0, $OwnerSid.LastIndexOf('-'))
    if ($GroupSid -cnotmatch ('^' + [regex]::Escape($machineSid) + '-[0-9]+$')) { return $false }
    if ($UserSid -cnotmatch ('^' + [regex]::Escape($machineSid) + '-[0-9]+$')) { return $false }
    if (-not $EnabledTokenGroup) { return $false }
    # The current identity is a user SID; a nested group has a different SID.
    # Do not depend on Windows-localized ObjectClass display values.
    return (@($Members | Where-Object { $null -ne $_.SID -and $_.SID.Value -ceq $UserSid }).Count -eq 1)
}

function Assert-FortisQwenMcpWindowsUser {
    if ($env:OS -cne 'Windows_NT') { throw 'Windows PowerShell is required.' }
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ($null -eq $identity.User) { throw 'FORTIS_QWEN_WINDOWS_IDENTITY_MISSING' }
    if ($identity.User.Value -ceq $script:FortisPolicy.OwnerSid) {
        return (Assert-FortisWindowsOwner)
    }
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Use a normal, non-elevated PowerShell window.'
    }
    # The local SAM group is admin-managed; no user-writable allowlist or env override.
    $group = Get-LocalGroup -Name 'Fortis-Qwen-MCP-Users' -ErrorAction Stop
    if ($null -eq $group.SID) { throw 'FORTIS_QWEN_LOCAL_GROUP_INVALID' }
    # Require explicit current direct membership as well as an enabled token group.
    # A stale token after a removal must not authorize a new MCP launch.
    $members = @(Get-LocalGroupMember -SID $group.SID -ErrorAction Stop)
    if (-not (Test-FortisQwenDirectGroupAdmission -OwnerSid $script:FortisPolicy.OwnerSid `
        -UserSid $identity.User.Value -GroupSid $group.SID.Value `
        -EnabledTokenGroup ($principal.IsInRole($group.SID)) -Members $members)) {
        throw 'FORTIS_QWEN_WINDOWS_USER_NOT_ALLOWED'
    }
    return $identity
}

function Get-FortisQwenMcpContainerContext {
    # No AllowStopped/start/repair branch. All security predicates remain canonical.
    $identity = Assert-FortisQwenMcpWindowsUser
    if ($identity.User.Value -ceq $script:FortisPolicy.OwnerSid) {
        return (Get-FortisContainerContext)
    }
    Assert-FortisPolicyIntegrity
    $docker = Get-FortisDockerPath
    $raw = @(& $docker inspect --type container --format '{{json .}}' -- $script:FortisPolicy.ContainerName 2>$null)
    if ($LASTEXITCODE -ne 0 -or $raw.Count -eq 0) { throw 'Fortis container is missing or Docker is unavailable.' }
    $info = ConvertFrom-FortisDockerInspectObject -Lines $raw -Kind 'container'
    Assert-FortisContainerPolicy -Info $info -DockerPath $docker
    if (-not $info.State.Running) { throw 'Fortis container is not running.' }
    return [pscustomobject]@{ DockerPath=$docker; ContainerId=[string]$info.Id; Info=$info }
}
