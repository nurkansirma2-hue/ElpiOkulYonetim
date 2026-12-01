@echo off
setlocal EnableExtensions
chcp 65001 >nul
title ElpiOkulYonetim - Guvenli GitHub Senkronizasyon V27
rem SYNC_VERSION: 27
rem V27: KLONLA dosya kilidi duzeltildi: BAT gecici dizinde ayrica calisir; AL/TAMAMLA/YAZ korunur.
rem Ana OkulYonetimSenkronize.bat dosyasi da acik YAZ onayiyla guncellenebilir.
rem Otomatik reset, stash, rebase, force-push veya remote degisikligi YAPMAZ.
rem KLONLA proje klasorunu yedek dizinine tasirken calisan cmd.exe/BAT
rem kaynagi kilitlemesin diye tum menu gecici konumdan baslatilir.
if /I "%~1"=="/WORKER" goto WORKER
set "SYNC_REPO_DIR=%~dp0"
set "SYNC_EXTERNAL_BAT=%TEMP%\ElpiOkulYonetim_Launch_V27_%RANDOM%_%RANDOM%.bat"
copy /b /y "%~f0" "%SYNC_EXTERNAL_BAT%" >nul
if errorlevel 1 (
  echo [HATA] BAT gecici konuma kopyalanamadi. Projeye dokunulmadi.
  pause
  exit /b 1
)
start "" /D "%TEMP%" "%ComSpec%" /c call "%SYNC_EXTERNAL_BAT%" /WORKER
if errorlevel 1 (
  echo [HATA] Ayrik islem baslatilamadi. Projeye dokunulmadi.
  pause
  exit /b 1
)
rem BAT'i baslatan orijinal cmd penceresi kapanir; hedef dizin serbest kalir.
exit /b 0
:WORKER
set "SYNC_BAT=%~f0"
set "SYNC_PS=%TEMP%\ElpiOkulYonetim_Sync_V27_%RANDOM%_%RANDOM%.ps1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $s=[IO.File]::ReadAllText($env:SYNC_BAT); $m=[regex]::Match($s,'(?m)^#===POWERSHELL_BASLANGIC===\r?$'); if(!$m.Success){throw 'Gomulu betik bulunamadi'}; [IO.File]::WriteAllText($env:SYNC_PS,$s.Substring($m.Index+$m.Length),[Text.UTF8Encoding]::new($true))"
if errorlevel 1 goto FAIL
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SYNC_PS%"
set "SYNC_EXIT=%ERRORLEVEL%"
del /q "%SYNC_PS%" >nul 2>&1
echo.
pause
exit /b %SYNC_EXIT%
:FAIL
if exist "%SYNC_PS%" del /q "%SYNC_PS%" >nul 2>&1
echo [HATA] Betik hazirlanamadi.
pause
exit /b 1
#===POWERSHELL_BASLANGIC===
$ErrorActionPreference = 'Stop'
$OutputEncoding = [Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
if ([string]::IsNullOrWhiteSpace($env:SYNC_REPO_DIR)) { throw 'Kaynak proje yolu alinamadi. Dosyalara dokunulmadi.' }
$repo = [IO.Path]::GetFullPath($env:SYNC_REPO_DIR).TrimEnd('\')
# Ilk BAT penceresinin kapanmasi icin kisa bekleme: klasorun tasinmasi kilitlenmesin.
Start-Sleep -Milliseconds 1400
$expectedRemote = 'https://github.com/nurkansirma2-hue/ElpiOkulYonetim.git'
$allowedRemotes = @($expectedRemote, 'git@github.com:nurkansirma2-hue/ElpiOkulYonetim.git')
$reportDir = Join-Path $env:LOCALAPPDATA 'OkulYonetim\SyncReports'
$log = [Collections.Generic.List[string]]::new()
$step = 'Baslangic'
$exitCode = 1
function Note([string]$t) { Write-Host $t; $log.Add($t) }
function RunGit([string[]]$GitArgs) {
    $oldPref = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $out = @(& git.exe -c core.quotepath=false @GitArgs 2>&1 | ForEach-Object { $_.ToString() })
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $oldPref }
    if ($code -ne 0) { throw ('Git basarisiz: git ' + ($GitArgs -join ' ') + ' | ' + ($out -join ' ')) }
    return $out
}
function GitText([string[]]$GitArgs) { return ((RunGit -GitArgs $GitArgs) -join "`n").Trim() }
function RunGitProgress([string[]]$GitArgs) {
    # Git'in ilerleme satirlari stderr uzerinden gelir. Bunlari yakalayip
    # bastirmak yerine dogrudan konsola aktaririz; parola penceresi de calisir.
    $oldPref = $ErrorActionPreference
    $start = Get-Date
    try {
        $ErrorActionPreference = 'Continue'
        Note 'Git islemi basladi. Indirme yuzdesi Git tarafindan ekrana yazilacak.'
        Note 'Baglanti kurulurken bir sure yuzde gorunmeyebilir; Git kimlik dogrulama penceresini de kontrol edin.'
        & git.exe -c core.quotepath=false @GitArgs
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $oldPref }
    $elapsed = [int]((Get-Date) - $start).TotalSeconds
    Note ('Git islemi bitti. Gecen sure: ' + $elapsed + ' saniye. Cikis kodu: ' + $code)
    if ($code -ne 0) { throw ('Git islemi basarisiz (cikis kodu ' + $code + '): git ' + ($GitArgs -join ' ')) }
}

function RestoreMissingFiles {
    # Yalniz Git indeksinde bulunan, disk uzerinde HIC bulunmayan dosyalari getir.
    # Mevcut dosya, klasor veya ZIP icerigi kesinlikle degistirilmez.
    $all = @(RunGit -GitArgs @('ls-files','--cached','--full-name')) | Where-Object { $_ }
    $added = 0
    $skipped = 0
    foreach ($relative in $all) {
        if ($relative.StartsWith('"') -or $relative -match "[`r`n]") {
            throw 'Ozel dosya yolu tespit edildi; otomatik tamamlama durduruldu.'
        }
        $target = Join-Path $repo ($relative.Replace('/','\'))
        if (Test-Path -LiteralPath $target) { $skipped++; continue }
        $parent = Split-Path -Parent $target
        if ((Test-Path -LiteralPath $parent) -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
            Note ('YOL CAKISMASI; atlandi: ' + $relative)
            $skipped++
            continue
        }
        # checkout-index -f kullanilmaz. Git, var olan dosyayi korur.
        RunGit -GitArgs @('checkout-index','--',$relative) | Out-Null
        $added++
        if (($added % 50) -eq 0) { Note ('Indirilen eksik dosya: ' + $added) }
    }
    Note ('EKSIK DOSYA TAMAMLAMA: ' + $added + ' dosya getirildi; ' + $skipped + ' mevcut/cakisan dosyaya dokunulmadi.')
}

function CheckBusy {
    foreach ($key in @('rebase-merge','rebase-apply','MERGE_HEAD','CHERRY_PICK_HEAD','REVERT_HEAD','BISECT_LOG')) {
        $path = GitText -GitArgs @('rev-parse','--git-path',$key)
        if (Test-Path -LiteralPath $path) { throw 'Devam eden Git islemi var; hicbir degisiklik yapilmadi.' }
    }
}
function Forbidden([string]$path) {
    $p = $path.Replace('\','/')
    return $p -match '(?i)(^|/)(\.env[^/]*|key\.properties|[^/]+\.(jks|keystore|p12|pfx|pem|key)|id_rsa|id_ed25519)$' -or
        $p -match '(?i)(^|/)(build|\.dart_tool|\.gradle|\.elpi-git-backups|\.codex-remote-attachments|work)/' -or
        $p -match '(?i)\.(apk|aab|ipa|bak|tmp)$' -or
        $p -match '(?i)(^|/)(android/local\.properties|Thumbs\.db|\.DS_Store)$' -or
        $p -match '(?i)^elpi_okul_yonetim/' -or
        $p -match '(?i)^(linux|windows)/flutter/generated_plugin_registrant\.(cc|h)$' -or
        $p -match '(?i)^(linux|windows)/flutter/generated_plugins\.cmake$' -or
        ($p -match '(?i)^OkulYonetimSenkronize_Guvenli_V[0-9]+\.bat$')
}
function CloneLatestSafely {
    $step = 'KLONLA - dogrulama'
    $target = 'C:\OkulYonetim'
    if ($repo -ine $target) { throw 'KLONLA yalniz C:\OkulYonetim konumundan baslatilir.' }
    $root = Get-Item -LiteralPath $target -Force -ErrorAction Stop
    if (-not $root.PSIsContainer -or ($root.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Hedef klasor normal bir dizin degil; islem guvenlik nedeniyle durduruldu.'
    }
    $step = 'GitHub master kontrolu'
    Note 'KLONLA - GitHub master dalinin son commit kimligi kontrol ediliyor.'
    $remoteLines = @(RunGit -GitArgs @('ls-remote','--heads',$expectedRemote,'refs/heads/master'))
    if ($remoteLines.Count -ne 1) { throw 'GitHub master dalina erisilemiyor; yerel dosyalar korundu.' }
    $remoteSha = (($remoteLines[0] -split '\s+')[0]).Trim()
    if ($remoteSha -notmatch '^[a-fA-F0-9]{40}$') { throw 'GitHub commit kimligi gecersiz.' }
    Note ('GitHub son commit: ' + $remoteSha)

    $step = 'Yerel inceleme'
    $items = @(Get-ChildItem -LiteralPath $target -Force -ErrorAction Stop)
    Note ('Mevcut klasor: ' + $target)
    Note ('Ust duzey oge sayisi: ' + $items.Count)
    foreach ($item in ($items | Select-Object -First 40)) { Note ('  ' + $item.Name) }
    if ($items.Count -gt 40) { Note '  ... diger dosyalar da yedekte saklanacak.' }
    Note 'UYARI: Git tarafindan izlenmeyen dosyalar, yerel commitler ve varsa veritabani dosyalari yeni klona aktarilmayacak.'
    Note 'Tum mevcut proje, C: surucusunde AYRI BIR YEDEK KLASORUNE tasinip korunacak.'
    $backupRoot = 'C:\OkulYonetim_Klon_Yedekleri'
    $backupPath = Join-Path $backupRoot ('OkulYonetim_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fffffff'))
    Note ('Yedek hedefi: ' + $backupPath)
    $step = 'Silme/yer degistirme onayi'
    $confirm = (Read-Host 'Eski klasoru yedege tasiyip yeniden klonlamak icin KLONLA ONAY yazin').Trim()
    if ($confirm -cne 'KLONLA ONAY') { Note 'IPTAL: Eski klasore dokunulmadi.'; return }

    $step = 'Yedek olusturma'
    if (-not (Test-Path -LiteralPath $backupRoot -PathType Container)) {
        New-Item -Path $backupRoot -ItemType Directory -Force | Out-Null
    }
    if (Test-Path -LiteralPath $backupPath) { throw 'Yedek yolu zaten var; islem durduruldu.' }
    # BAT gecici konumdan calistigi icin kendisi hedef klasoru kilitlemez.
    # Diger programlar kilitliyse tasima durur, dosyalar korunur.
    Set-Location -LiteralPath 'C:\'
    try {
        Move-Item -LiteralPath $target -Destination $backupPath -ErrorAction Stop
    } catch {
        throw ('Klasor baska bir program tarafindan kullanimda olabilir. Android Studio, VS Code, Explorer ve C:\OkulYonetim konumundaki terminalleri kapatip yeniden deneyin. Ayrinti: ' + $_.Exception.Message)
    }
    if ((Test-Path -LiteralPath $target) -or -not (Test-Path -LiteralPath $backupPath -PathType Container)) {
        throw 'Yedek tasima dogrulanamadi; klonlama yapilmadi.'
    }
    $backupItems = @(Get-ChildItem -LiteralPath $backupPath -Force -ErrorAction Stop)
    if ((($items.Name | Sort-Object) -join "`n") -cne (($backupItems.Name | Sort-Object) -join "`n")) {
        throw 'Yedek icerigi tutarsiz; klonlama baslatilmadi. Yedek korundu.'
    }
    Note ('YEDEK OLUSTURULDU: ' + $backupPath)

    $step = 'GitHub master klonlama'
    Note 'Klonlama basladi. Git yuzdeleri konsolda gorunecektir.'
    try {
        RunGitProgress -GitArgs @('clone','--progress','--branch','master','--single-branch',$expectedRemote,$target)
    } catch {
        Note ('KLONLAMA BASARISIZ. ESKI PROJE YEDEKTE: ' + $backupPath)
        throw
    }

    $step = 'Klonlama sonrasi dogrulama'
    if (-not (Test-Path -LiteralPath (Join-Path $target '.git') -PathType Container)) {
        throw ('Klonun .git klasoru bulunamadi. Eski proje yedegi: ' + $backupPath)
    }
    $localSha = GitText -GitArgs @('-C',$target,'rev-parse','HEAD')
    $branch = GitText -GitArgs @('-C',$target,'branch','--show-current')
    $origin = GitText -GitArgs @('-C',$target,'remote','get-url','origin')
    $currentRemote = @(RunGit -GitArgs @('ls-remote','--heads',$expectedRemote,'refs/heads/master'))
    if ($currentRemote.Count -ne 1) { throw 'GitHub son commit yeniden okunamadi. Yedek korundu.' }
    $currentSha = (($currentRemote[0] -split '\s+')[0]).Trim()
    Note ('Yerel commit: ' + $localSha)
    Note ('GitHub commit: ' + $currentSha)
    if ($branch -cne 'master' -or $origin -cne $expectedRemote -or $localSha -cne $currentSha) {
        throw ('GitHub master ile birebir eslesme dogrulanamadi. Eski proje yedegi: ' + $backupPath)
    }
    Note 'BASARILI: C:\OkulYonetim, GitHub master son commit ile esitlendi.'
    Note ('ESKI PROJE YEDEGI: ' + $backupPath)
    Note 'Eski yerel dosyalar ve veritabani yeni klona otomatik aktarilmadi.'
    Note 'GitHub deposundaki BAT eskiyse, klon sonrasi oradaki BAT surumu kullanilir.'
    Note 'V27 dosyasini tekrar kullanmak icin indirdiginiz kopyasini saklayin.'
}

function RemoteHead([string]$branch) {
    $results = @(RunGit -GitArgs @('ls-remote','--heads','origin',('refs/heads/' + $branch)))
    if ($results.Count -ne 1) { throw ('GitHub uzerinde ' + $branch + ' dali bulunamadi; otomatik dal/depo olusturulmadi.') }
    return (($results[0] -split "`t",2)[0]).Trim()
}
try {
    if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) { throw 'Git for Windows bulunamadi.' }
    if ($repo -ine 'C:\OkulYonetim') {
        throw ('Guvenlik: Bu BAT yalniz C:\OkulYonetim proje yolunda calisir. Bulunan: ' + $repo)
    }
    $mode = (Read-Host 'KLONLA = yedek alarak GitHub son master surumunu indir / normal AL-TAMAMLA-YAZ icin Enter').Trim()
    if ($mode -ceq 'KLONLA') {
        CloneLatestSafely
        $exitCode = 0
        return
    }
    if ($mode -cne '') { throw 'Gecersiz secim. Yerel dosyalara dokunulmadi.' }
    if (-not (Test-Path -LiteralPath (Join-Path $repo '.git'))) {
        $step = 'Tek klasorde ilk Git kurulumu'
        Note 'ZIP olarak indirilmis proje tespit edildi (.git yok).'
        Note ('Tek proje klasoru: ' + $repo)
        Note 'Mevcut hicbir proje dosyasi silinmeyecek, tasinmayacak veya uzerine yazilmayacak.'
        Note 'GitHub a commit/push YAPILMAYACAK. Yeni proje klasoru OLUSTURULMAYACAK.'
        $install = (Read-Host 'Bu klasore sadece Git baglantisi kurmak icin KUR yazin / iptal Enter').Trim()
        if ($install -cne 'KUR') { Note 'IPTAL: Hicbir degisiklik yapilmadi.'; $exitCode = 0; return }
        $step = 'GitHub varsayilan dal tespiti'
        Set-Location -LiteralPath $repo
        $remoteInfo = @(RunGit -GitArgs @('ls-remote','--symref',$expectedRemote,'HEAD'))
        $headLine = @($remoteInfo | Where-Object { $_ -match '^ref:\s+refs/heads/[^\s]+\s+HEAD$' })
        if ($headLine.Count -ne 1 -or $headLine[0] -notmatch '^ref:\s+refs/heads/([^\s]+)\s+HEAD$') {
            throw 'GitHub varsayilan dalini dogrulayamadi; islem baslatilmadi.'
        }
        $initialBranch = $Matches[1]
        if ($initialBranch -notmatch '^[a-zA-Z0-9._/-]+$') { throw 'Gecersiz Git dali adi; islem yapilmadi.' }
        Note ('GitHub varsayilan dali: ' + $initialBranch)
        $step = 'Git metadata olusturma'
        RunGit -GitArgs @('init','-b',$initialBranch) | Out-Null
        RunGit -GitArgs @('remote','add','origin',$expectedRemote) | Out-Null
        $step = 'GitHub gecmisini getirme'
        Note 'GitHub gecmisi indiriliyor (fetch); mevcut dosyalar degistirilmiyor...'
        RunGitProgress -GitArgs @('fetch','--progress','--no-tags','origin',('refs/heads/' + $initialBranch + ':refs/remotes/origin/' + $initialBranch))
        $fetched = GitText -GitArgs @('rev-parse','FETCH_HEAD')
        $remoteSha = RemoteHead $initialBranch
        if ($fetched -ne $remoteSha) { throw 'GitHub commit dogrulamasi basarisiz; dosyalar korunuyor.' }
        $step = 'Git gecmisi baglama'
        # read-tree yalniz Git indeksini ayarlar; calisma klasorundeki dosyalari DEGISTIRMEZ.
        RunGit -GitArgs @('read-tree',$fetched) | Out-Null
        RunGit -GitArgs @('update-ref',('refs/heads/' + $initialBranch),$fetched) | Out-Null
        RunGit -GitArgs @('branch','--set-upstream-to',('origin/' + $initialBranch),$initialBranch) | Out-Null
        $step = 'Eksik proje dosyalarini indirme'
        Note 'GitHub kaynaklarindan yalniz eksik dosyalar olusturuluyor; mevcut dosyalar korunuyor...'
        RestoreMissingFiles
        Note 'BASARILI: Git baglantisi mevcut C:\OkulYonetim icinde kuruldu.'
        Note 'ZIP dosyalari aynen korundu. GitHub ile yerel farklari inceleyebilirsiniz.'
        $difference = @(RunGit -GitArgs @('status','--short','--untracked-files=all'))
        Note ('Yerel fark sayisi: ' + $difference.Count)
        foreach ($line in $difference) { Note ('  ' + $line) }
        Note 'Fark varsa AL/YAZ otomatik calistirilmaz. BAT dosyasini yeniden calistirin.'
        $exitCode = 0
        return
    }
    Set-Location -LiteralPath $repo
    $top = GitText -GitArgs @('rev-parse','--show-toplevel')
    if ([IO.Path]::GetFullPath($top).TrimEnd('\') -ine $repo) { throw 'Beklenmeyen Git proje koku.' }
    CheckBusy
    $branch = GitText -GitArgs @('branch','--show-current')
    if (-not $branch) { throw 'Aktif dal bulunamadi (detached HEAD).' }
    $origin = GitText -GitArgs @('remote','get-url','origin')
    if ($origin -notin $allowedRemotes) { throw ('Origin beklenen depo degil: ' + $origin) }
    $pushUrls = @(RunGit -GitArgs @('remote','get-url','--push','--all','origin'))
    if ($pushUrls.Count -ne 1 -or $pushUrls[0] -notin $allowedRemotes) { throw 'Push adresi beklenen GitHub deposu degil.' }
    $step = 'Onizleme'
    Note '=== GUVENLI ONIZLEME: HENUZ PROJE DOSYALARI/GIT KAYDI DEGISTIRILMEDI ==='
    Note ('Yerel proje: ' + $repo)
    Note ('GitHub adresi: ' + $origin)
    Note ('Aktif dal: ' + $branch)
    $status = @(RunGit -GitArgs @('status','--short','--untracked-files=all'))
    Note ('Yerel degisiklik satiri: ' + $status.Count)
    foreach ($line in $status) { Note ('  ' + $line) }
    $staged = @(RunGit -GitArgs @('diff','--cached','--name-only','--no-renames')) | Where-Object { $_ }
    $unstaged = @(RunGit -GitArgs @('diff','--name-only','--no-renames')) | Where-Object { $_ }
    $untracked = @(RunGit -GitArgs @('ls-files','--others','--exclude-standard')) | Where-Object { $_ }
    $changed = @($staged + $unstaged + $untracked | Sort-Object -Unique)
    if (@($changed | Where-Object { $_.StartsWith('"') -or $_ -match '[
	]' }).Count) {
        throw 'Ozel karakterli/quoted dosya adlari var; elle inceleme gerekli.'
    }
    $blockedStaged = @($staged | Where-Object { Forbidden $_ })
    $trackedChanges = @($staged + $unstaged | Sort-Object -Unique)
    $blockedTracked = @($trackedChanges | Where-Object { Forbidden $_ })
    $excluded = @($changed | Where-Object { Forbidden $_ })
    $eligible = @($changed | Where-Object { -not (Forbidden $_) })
    if ($excluded.Count) { Note ('HARIC/KORUMALI: ' + ($excluded -join ', ')) }
    Note ('Gonderime uygun degisen dosya sayisi: ' + $eligible.Count)
    foreach ($path in $eligible) { Note ('  UYGUN: ' + $path + $(if ($staged -ccontains $path) { ' [STAGED]' } else { '' })) }
    $deleted = @(RunGit -GitArgs @('diff','--name-only','--diff-filter=D','HEAD'))
    if ($deleted.Count -ge 20) { throw '20 veya daha fazla takip edilen dosya silinmis; elle inceleme gerekir.' }
    $remoteBefore = RemoteHead $branch
    $localHead = GitText -GitArgs @('rev-parse','HEAD')
    Note ('Yerel HEAD: ' + $localHead)
    Note ('GitHub HEAD: ' + $remoteBefore)
    Note 'GitHub -> Yerel: Yerel degisiklikler korunarak, yalniz cakismasiz fast-forward; YAZ yetkisi sayilmaz.'
    Note 'Yerel -> GitHub: Yalniz UYGUN dosyalar, mevcut staged dahil; YAZ onayi zorunlu.'
    Note 'Reset, rebase, stash, force push, git clean ve otomatik silme YOK.'
    # Remote commit local object database'de yoksa merge-base sonucuna guvenmeyiz.
    # AL, fetch sonrasi --ff-only ile yerel degisiklikleri korur.
    if ($remoteBefore -ne $localHead) {
        Note 'FARKLI HEAD: GitHub degisiklikleri varsa AL ile fast-forward denenebilir; ayrisma varsa durur.'
    }
    $answer = (Read-Host 'Secim: GitHub dan guncellemek icin AL / eksik dosyalar icin TAMAMLA / Yereli gondermek icin YAZ / vazgec Enter').Trim()
    if ($answer -ceq 'TAMAMLA') {
        $step = 'Eksik dosyalari guvenle tamamlama'
        Note 'Yalnizca Git deposunda takip edilen ve bilgisayarda bulunmayan dosyalar getirilecek.'
        RestoreMissingFiles
        $exitCode = 0
    }
    elseif ($answer -ceq 'AL') {
        $step = 'AL oncesi kontrol'
        # Yereldeki alakasiz makine dosyalari ve takip edilen dosyalar korunur.
        # Cakisma kontrolu fetch sonrasi GitHub'dan gelen gercek dosya listesine gore yapilir.
        CheckBusy
        if ((GitText -GitArgs @('rev-parse','HEAD')) -ne $localHead) { throw 'Yerel HEAD onizlemeden sonra degisti.' }
        if ((RemoteHead $branch) -ne $remoteBefore) { throw 'GitHub onizlemeden sonra degisti; yeniden calistirin.' }
        $step = 'GitHub fetch'
        RunGitProgress -GitArgs @('fetch','--progress','--no-tags','origin',('refs/heads/' + $branch))
        $fetchHead = GitText -GitArgs @('rev-parse','FETCH_HEAD')
        if ($fetchHead -ne $remoteBefore) { throw 'Fetch sonucu beklenen commit degil; birlestirme yapilmadi.' }
        & git.exe merge-base --is-ancestor $localHead $fetchHead
        if ($LASTEXITCODE -ne 0) { throw 'Git gecmisleri ayrismis (fast-forward mumkun degil); merge/rebase yapilmadi.' }
        $step = 'Cakisma kontrolu'
        # GitHub tarafindan degisecek dosyalar ve yerel staged/unstaged/untracked dosyalar
        # ayniysa (veya dosya/klasor yolu cakisiyorsa) en ufak riskte dur.
        $incoming = @(RunGit -GitArgs @('diff','--name-only','--no-renames',$localHead,$fetchHead)) | Where-Object { $_ }
        $currentTracked = @(@(RunGit -GitArgs @('diff','--cached','--name-only','--no-renames')) + @(RunGit -GitArgs @('diff','--name-only','--no-renames')) | Where-Object { $_ })
        $currentUntracked = @(RunGit -GitArgs @('ls-files','--others','--exclude-standard')) | Where-Object { $_ }
        $localPaths = @($currentTracked + $currentUntracked | Sort-Object -Unique)
        $conflicts = @(
            foreach ($remotePath in $incoming) {
                $normalizedRemote = $remotePath.Replace('\','/')
                foreach ($localPath in $localPaths) {
                    $normalizedLocal = $localPath.Replace('\','/')
                    if ($normalizedRemote -ieq $normalizedLocal -or
                        $normalizedRemote.StartsWith(($normalizedLocal + '/'),[StringComparison]::OrdinalIgnoreCase) -or
                        $normalizedLocal.StartsWith(($normalizedRemote + '/'),[StringComparison]::OrdinalIgnoreCase)) {
                        $remotePath
                        break
                    }
                }
            }
        )
        if ($conflicts.Count) {
            Note ('CAKISAN DOSYALAR: ' + ($conflicts -join ', '))
            throw 'GitHub guncellemesi yerelde degistirilmis dosyalarla cakisiyor. Yerel dosyalar korundu.'
        }
        if ((GitText -GitArgs @('rev-parse','HEAD')) -ne $localHead) { throw 'Yerel HEAD fetch sonrasinda degisti.' }
        if ((RemoteHead $branch) -ne $remoteBefore) { throw 'GitHub fetch sonrasi degisti; birlestirme yapilmadi.' }
        Note ('GitHub dan degisecek dosya: ' + $incoming.Count + '; yerel degisiklikler korunuyor.')
        $step = 'Fast-forward'
        # Git, indeks ve izlenmeyen dosyalar acisindan ek guvenlik kontrolu de yapar.
        # Cakisma tespit ederse --ff-only islemi hata verir; reset/stash/clean uygulanmaz.
        RunGit -GitArgs @('merge','--ff-only','FETCH_HEAD') | Out-Host
        Note ('BASARILI: GitHub guncellemeleri yerel ' + $branch + ' dalina alindi.')
        Note 'NOT: Calisan BAT dosyasi guncellendiyse sonraki calistirmada yeni kod devreye girer.'
        $exitCode = 0
    }
    elseif ($answer -ceq 'YAZ') {
        $step = 'YAZ oncesi kontrol'
        if ($blockedTracked.Count) { throw ('Takip edilen korumali dosyalar degismis: ' + ($blockedTracked -join ', ')) }
        if ($blockedStaged.Count) { throw ('Staging alaninda korumali dosya var: ' + ($blockedStaged -join ', ')) }
        CheckBusy
        if ((GitText -GitArgs @('rev-parse','HEAD')) -ne $localHead) { throw 'HEAD onizlemeden sonra degisti.' }
        if ((RemoteHead $branch) -ne $remoteBefore) { throw 'GitHub onizlemeden sonra degisti.' }
        # Yalniz gonderilebilir dosyalari karsilastir. Gradle/Flutter tarafindan
        # anlik olusturulan HARIC dosyalar YAZ islemini gereksiz durdurmasin.
        # Staging alani ise tam olarak onizlemede oldugu gibi kalmalidir.
        $stagedNow = @(RunGit -GitArgs @('diff','--cached','--name-only','--no-renames')) | Where-Object { $_ }
        if (($stagedNow -join "`n") -cne ($staged -join "`n")) { throw 'Staging listesi onizlemeden sonra degisti.' }
        $unstagedNow = @(RunGit -GitArgs @('diff','--name-only','--no-renames')) | Where-Object { $_ }
        $untrackedNow = @(RunGit -GitArgs @('ls-files','--others','--exclude-standard')) | Where-Object { $_ }
        $currentChanged = @($stagedNow + $unstagedNow + $untrackedNow | Sort-Object -Unique)
        $currentEligible = @($currentChanged | Where-Object { -not (Forbidden $_) })
        if (($currentEligible -join "`n") -cne ($eligible -join "`n")) {
            throw 'Gonderilebilir dosya listesi degisti; yeniden calistirin.'
        }
        $currentBlockedTracked = @($stagedNow + $unstagedNow | Sort-Object -Unique | Where-Object { Forbidden $_ })
        if ($currentBlockedTracked.Count) { throw ('Takip edilen korumali dosyalar degismis: ' + ($currentBlockedTracked -join ', ')) }
        # Uzak HEAD yerelde yoksa gonderime izin verme: once AL ile guncelleme alinmali.
        & git.exe cat-file -e ($remoteBefore + '^{commit}') 2>$null
        if ($LASTEXITCODE -ne 0) { throw 'GitHub commit yerelde bilinmiyor; once guvenli AL veya ayri inceleme gerekir.' }
        & git.exe merge-base --is-ancestor $remoteBefore HEAD
        if ($LASTEXITCODE -ne 0) { throw 'GitHub, yerel HEAD atasi degil. Once AL/ayri inceleme gerekli.' }
        $pending = [int](GitText -GitArgs @('rev-list','--count',($remoteBefore + '..HEAD')))
        Note ('GitHub icin bekleyen yerel commit: ' + $pending)
        if ($pending -gt 0) {
            $pendingPaths = @(RunGit -GitArgs @('log','--format=','--name-only','--no-renames',($remoteBefore + '..HEAD'))) | Where-Object { $_ }
            if (@($pendingPaths | Where-Object { Forbidden $_ }).Count) { throw 'Bekleyen commit gecmisinde korumali dosyalar var; gonderim durduruldu.' }
            $objects = @(RunGit -GitArgs @('rev-list','--objects',($remoteBefore + '..HEAD')))
            foreach ($entry in $objects) {
                $oid = ($entry -split ' ',2)[0]
                if ((GitText -GitArgs @('cat-file','-t',$oid)) -eq 'blob' -and [long](GitText -GitArgs @('cat-file','-s',$oid)) -ge 100000000L) {
                    throw ('Gonderilecek gecmiste 100 MB veya buyuk dosya var: ' + $oid)
                }
            }
        }
        if ($pending -eq 0 -and $eligible.Count -eq 0) {
            Note 'Gonderilecek degisiklik yok.'
            $exitCode = 0
        } else {
            # YAZ secimi onizlemede gorunen silmeleri de kapsar. Yine de ikinci onay iste.
            $confirm = (Read-Host ('ONAY: ' + $eligible.Count + ' uygun dosya (staged dahil) ve bekleyen commitleri GitHub a gondermek icin tekrar YAZ yazin')).Trim()
            if ($confirm -cne 'YAZ') { Note 'IPTAL: GitHub a gonderim yapilmadi.'; $exitCode = 0 }
            else {
                if ((RemoteHead $branch) -ne $remoteBefore) { throw 'GitHub onay sirasinda degisti.' }
                $step = 'Git add/commit'
                foreach ($path in $eligible) { RunGit -GitArgs @('add','-A','--',$path) | Out-Null }
                $stagedPaths = @(RunGit -GitArgs @('diff','--cached','--name-only','--no-renames')) | Where-Object { $_ }
                if (@($stagedPaths | Where-Object { Forbidden $_ }).Count) { throw 'Staging alanina korumali dosya girdi; push yapilmadi.' }
                & git.exe diff --cached --quiet
                if ($LASTEXITCODE -eq 1) {
                    RunGit -GitArgs @('commit','-m',('Onayli cift yonlu senkronizasyon - ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))) | Out-Host
                    Note 'Yerel commit olusturuldu.'
                } elseif ($LASTEXITCODE -ne 0) { throw 'Commit oncesi diff kontrolu basarisiz.' }
                $step = 'Push'
                RunGit -GitArgs @('push','origin',('HEAD:refs/heads/' + $branch)) | Out-Host
                Note ('BASARILI: GitHub a normal push tamamlandi. Dal: ' + $branch)
                $exitCode = 0
            }
        }
    } else {
        Note 'IPTAL: Herhangi bir fetch/merge/add/commit/push yapilmadi.'
        $exitCode = 0
    }
} catch {
    Note ('DURDURULDU (' + $step + '): ' + $_.Exception.Message)
    Note 'Reset/stash/force push yapilmadi. KLONLA onaylandiysa eski proje yedek dizininde korunur.'
} finally {
    try {
        New-Item -ItemType Directory -Force -Path $reportDir | Out-Null
        $report = Join-Path $reportDir ('Guvenli_Senkronizasyon_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '.txt')
        $log.Add('Rapor: ' + $report)
        [IO.File]::WriteAllLines($report,$log,[Text.UTF8Encoding]::new($true))
        Write-Host ('Rapor: ' + $report)
    } catch { Write-Host ('Rapor kaydi olusturulamadi: ' + $_.Exception.Message) }
}
exit $exitCode
