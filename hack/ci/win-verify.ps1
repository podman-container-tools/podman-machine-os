# Output info so we know what version we are testing.
wsl --version

Write-Host "Updating PATH environment variable to include Podman's bin directory`n"
$env:Path = $env:Path + ";" + [System.Environment]::GetEnvironmentVariable("Path", "Machine") +
            ";" +
            [System.Environment]::GetEnvironmentVariable("Path", "User")

# Prefer a client built from PODMAN_CLIENT_PR (gvproxy via winmake win-gvproxy into $BINDIR).
$prClient = Join-Path (Get-Location) "podman\bin\windows\podman.exe"
if ($env:PODMAN_CLIENT_PR -and (Test-Path $prClient)) {
    $Env:PODMAN_BINARY = (Resolve-Path $prClient).Path
    Write-Host "Using PR #$($env:PODMAN_CLIENT_PR) client: $Env:PODMAN_BINARY"
    & $Env:PODMAN_BINARY --version
} else {
    Write-Host "Podman version"
    podman.exe --version
}

$Env:CONTAINERS_MACHINE_PROVIDER = "${ENV:PROVIDER}"
$Env:MACHINE_IMAGE_PATH="..\${ENV:MACHINE_IMAGE}"
.\bin\ginkgo -v .\verify
if ( ($LASTEXITCODE -ne $null) -and ($LASTEXITCODE -ne 0) ) {
    throw "Exit code = '$LASTEXITCODE' running ginkgo"
}
