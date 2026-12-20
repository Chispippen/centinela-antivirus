# ==============================================================================
# ESCUDO Y AUDITOR DE APPS JACE (NOMAD, BODYCHISP, ASISTENTE CHISPA)
# Parte de Chispippen Antivirus (Chisparo Security Edition)
# ==============================================================================

$ScratchRoot = "C:\Users\jacec\.gemini\antigravity\scratch"
$Apps = @(
    @{ Name = "NOMAD (chisparo-world)"; Path = (Join-Path $ScratchRoot "chisparo-world"); Type = "Web/GitHub Pages" },
    @{ Name = "BodyChisp"; Path = (Join-Path $ScratchRoot "bodychisp"); Type = "PWA/Web" },
    @{ Name = "Asistente Chispa (jace-asistente-vip)"; Path = (Join-Path $ScratchRoot "jace-asistente-vip"); Type = "Servidor Node.js + WhatsApp + Tunnel" }
)

$SecretPatterns = @(
    'AIza[0-9A-Za-z\-_]{35}',
    'ghp_[0-9A-Za-z]{36}',
    'gho_[0-9A-Za-z]{36}',
    'sk-[0-9A-Za-z]{20,}',
    '-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----'
)

$totalRisks = 0
Write-Output "=== AUDITORIA DE SEGURIDAD DE APPS JACE ==="

foreach ($app in $Apps) {
    Write-Output ""
    Write-Output ">>> APP: $($app.Name) [$($app.Type)]"
    if (-not (Test-Path $app.Path)) {
        Write-Output "  [INFO] Carpeta no encontrada localmente en $($app.Path)"
        continue
    }

    # 1. Verificar .gitignore
    $gi = Join-Path $app.Path ".gitignore"
    if (Test-Path $gi) {
        Write-Output "  [OK] .gitignore presente."
    } else {
        $totalRisks++
        Write-Output "  [RIESGO] Falta .gitignore (podrian subirse archivos privados a GitHub)."
    }

    # 2. Buscar secretos/API keys filtradas en archivos de codigo (excluyendo node_modules, .git, .wa_auth)
    $codeFiles = Get-ChildItem -Path $app.Path -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object {
            $_.FullName -notmatch '\\(node_modules|\.git|\.wa_auth|\.models_cache|bin)\\' -and
            $_.Extension -match '\.(js|mjs|ts|html|json|css|md|yml|yaml)$' -and
            $_.Length -lt 1MB
        }

    $secretHits = 0
    foreach ($cf in $codeFiles) {
        $content = Get-Content -Path $cf.FullName -Raw -ErrorAction SilentlyContinue
        if ($content) {
            foreach ($pat in $SecretPatterns) {
                if ($content -match $pat) {
                    $secretHits++
                    $totalRisks++
                    Write-Output "  [ALERTA CRITICA] Posible llave/token secreto encontrado en: $($cf.Name)"
                }
            }
        }
    }
    if ($secretHits -eq 0) {
        Write-Output "  [OK] 0 API keys, tokens o llaves privadas filtradas en el codigo."
    }

    # 3. Revisar protecciones de servidor si tiene server.js o server.mjs
    $srvJs = Join-Path $app.Path "server.js"
    $srvMjs = Join-Path $app.Path "server.mjs"
    $srvFile = if (Test-Path $srvJs) { $srvJs } elseif (Test-Path $srvMjs) { $srvMjs } else { $null }
    if ($srvFile) {
        $srvContent = Get-Content $srvFile -Raw -ErrorAction SilentlyContinue
        $hasHeaders = ($srvContent -match 'helmet|X-Frame-Options|X-Content-Type-Options')
        $hasRateLimit = ($srvContent -match 'rateLimit|rate-limit|loginAttempts|maxAttempts')
        $hasAuth = ($srvContent -match '/api/auth/login|Authorization|x-api-key')

        if ($hasHeaders) { Write-Output "  [OK] Cabeceras anti-clickjacking/XSS presentes." }
        else { $totalRisks++; Write-Output "  [MEJORA] Faltan cabeceras HTTP de seguridad (X-Frame-Options / X-Content-Type-Options / CSP)." }

        if ($hasRateLimit) { Write-Output "  [OK] Proteccion anti-fuerza bruta (Rate Limit) detectada." }
        else { $totalRisks++; Write-Output "  [RIESGO MEDIO] Sin Rate Limit anti-fuerza bruta en el servidor." }

        if ($hasAuth) { Write-Output "  [OK] Autenticacion activa en rutas del servidor." }
    }
}

# 4. Revisar puertos Node expuestos en 0.0.0.0
Write-Output ""
Write-Output ">>> REVISION DE PUERTOS EXPUESTOS EN LA RED LOCAL"
$exposed = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue |
    Where-Object { $_.LocalAddress -eq '0.0.0.0' -and $_.LocalPort -in @(3847, 3850, 3000, 5173, 8080) }
if ($exposed) {
    foreach ($e in $exposed) {
        $pn = (Get-Process -Id $e.OwningProcess -ErrorAction SilentlyContinue).ProcessName
        $totalRisks++
        Write-Output "  [AVISO] Puerto $($e.LocalPort) ($pn) escucha en 0.0.0.0 (visible a otros equipos de tu Wi-Fi). Recomendado: 127.0.0.1."
    }
} else {
    Write-Output "  [OK] Ningun servidor de desarrollo expuesto en 0.0.0.0."
}

Write-Output ""
Write-Output "=== RESUMEN: $totalRisks hallazgos/mejoras detectadas ==="
