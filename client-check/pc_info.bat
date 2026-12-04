@echo off
chcp 65001 > nul
setlocal EnableDelayedExpansion

REM ============================================================
REM Тема: Диагностика и аудит клиентского компьютера (Часть 2)
REM Автор: Дорошенко
REM Дата: 2026
REM ============================================================

set "REPORT_FILE=%~dp0pc_report.txt"
set "RAW_APPS_FILE=%TEMP%\pc_audit_raw_apps_%RANDOM%.txt"
set "APPS_FILE=%TEMP%\pc_audit_apps_%RANDOM%.txt"

set /a CHECKED_CATS=0
set /a RECS_COUNT=0

REM Формируем новый отчёт с временной меткой (избегаем проблем с локалью/запятыми через PowerShell)
set "TIMESTAMP="
for /f "usebackq delims=" %%t in (`powershell -NoProfile -Command "Get-Date -Format 'yyyy-MM-dd HH:mm:ss'"`) do set "TIMESTAMP=%%t"
if not defined TIMESTAMP set "TIMESTAMP=%DATE% %TIME%"

> "%REPORT_FILE%" echo ====================================================
>> "%REPORT_FILE%" echo       ДИАГНОСТИКА И АУДИТ КОМПЬЮТЕРА
>> "%REPORT_FILE%" echo ====================================================
>> "%REPORT_FILE%" echo Дата и время формирования: !TIMESTAMP!
echo.

call :log "===================================================="
call :log "      ДИАГНОСТИКА И АУДИТ КОМПЬЮТЕРА"
call :log "===================================================="
call :log "Дата и время формирования: !TIMESTAMP!"
call :log_empty

REM --- 1. Операционная система ---
call :log "[Операционная система]"
set "OS_INFO="
for /f "usebackq delims=" %%o in (`powershell -NoProfile -Command "$os = Get-CimInstance Win32_OperatingSystem; if ($os) { \"$($os.Caption) (Версия $($os.Version))\" }"`) do set "OS_INFO=%%o"
if not defined OS_INFO (
    for /f "tokens=1,* delims==" %%a in ('wmic os get Caption,Version /value 2^>nul') do (
        if /i "%%a"=="Caption" set "OS_CAP=%%b"
        if /i "%%a"=="Version" set "OS_VER=%%b"
    )
    if defined OS_CAP set "OS_INFO=!OS_CAP! (Версия !OS_VER!)"
)
if defined OS_INFO (
    call :log "Система: !OS_INFO!"
) else (
    call :log "Система: не удалось получить данные об ОС."
)
call :log_empty

REM --- 2. Процессор ---
call :log "[Процессор]"
set "CPU_INFO="
for /f "usebackq delims=" %%c in (`powershell -NoProfile -Command "(Get-CimInstance Win32_Processor | Select-Object -First 1 -ExpandProperty Name)"`) do set "CPU_INFO=%%c"
if not defined CPU_INFO (
    for /f "tokens=2 delims==" %%a in ('wmic cpu get Name /value 2^>nul') do if not "%%a"=="" set "CPU_INFO=%%a"
)
if defined CPU_INFO (
    call :log "Процессор: !CPU_INFO!"
) else (
    call :log "Процессор: не удалось получить данные о процессоре."
)
call :log_empty

REM --- 3. Оперативная память ---
call :log "[Оперативная память]"
set "TOTAL_GB="
set "FREE_GB="
for /f "usebackq tokens=1,2 delims=;" %%a in (`powershell -NoProfile -Command "$os = Get-CimInstance Win32_OperatingSystem; if ($os) { '{0};{1}' -f [math]::Round($os.TotalVisibleMemorySize / 1MB, 1), [math]::Round($os.FreePhysicalMemory / 1MB, 1) }"`) do (
    set "TOTAL_GB=%%a"
    set "FREE_GB=%%b"
)
if not defined TOTAL_GB (
    set "total_kb="
    set "free_kb="
    for /f "tokens=2 delims==" %%a in ('wmic OS get TotalVisibleMemorySize /value 2^>nul') do set "total_kb=%%a"
    for /f "tokens=2 delims==" %%a in ('wmic OS get FreePhysicalMemory /value 2^>nul') do set "free_kb=%%a"
    if defined total_kb set /a TOTAL_GB=!total_kb! / 1048576
    if defined free_kb set /a FREE_GB=!free_kb! / 1048576
)
if defined TOTAL_GB (
    call :log "Всего памяти: !TOTAL_GB! ГБ"
) else (
    call :log "Всего памяти: не удалось получить данные."
)
if defined FREE_GB (
    call :log "Свободно памяти: !FREE_GB! ГБ"
) else (
    call :log "Свободно памяти: не удалось получить данные."
)
call :log_empty

REM --- 4. Свободное место на диске C ---
call :log "[Диск C]"
set "SIZE_GB="
set "FREE_DISK_GB="
for /f "usebackq tokens=1,2 delims=;" %%a in (`powershell -NoProfile -Command "$d = Get-CimInstance Win32_LogicalDisk -Filter \"DeviceID='C:'\" -ErrorAction SilentlyContinue; if ($d -and $d.Size) { '{0};{1}' -f [math]::Round($d.Size / 1GB, 1), [math]::Round($d.FreeSpace / 1GB, 1) }"`) do (
    set "SIZE_GB=%%a"
    set "FREE_DISK_GB=%%b"
)
if not defined SIZE_GB (
    set "size_b="
    set "free_b="
    for /f "tokens=2 delims==" %%a in ('wmic logicaldisk where DeviceID^='C:' get Size /value 2^>nul') do set "size_b=%%a"
    for /f "tokens=2 delims==" %%a in ('wmic logicaldisk where DeviceID^='C:' get FreeSpace /value 2^>nul') do set "free_b=%%a"
    if defined size_b set /a SIZE_GB=!size_b! / 1073741824
    if defined free_b set /a FREE_DISK_GB=!free_b! / 1073741824
)
if defined SIZE_GB (
    call :log "Размер диска C: !SIZE_GB! ГБ"
) else (
    call :log "Размер диска C: не удалось получить данные."
)
if defined FREE_DISK_GB (
    call :log "Свободно на диске C: !FREE_DISK_GB! ГБ"
) else (
    call :log "Свободно на диске C: не удалось получить данные."
)
call :log_empty

REM --- 5. Сбор списка установленных программ (64-бит и 32-бит) ---
echo Идёт сбор списка установленных программ из реестра, подождите...
> "%RAW_APPS_FILE%" type nul

for %%K in (
    "HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall"
    "HKLM\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
) do (
    for /f "tokens=1,2,*" %%A in ('reg query %%K /s /v DisplayName 2^>nul ^| findstr /I /C:"DisplayName"') do (
        if not "%%C"=="" (
            set "APP_NAME=%%C"
            set "APP_NAME=!APP_NAME:    =!"
            if not "!APP_NAME!"=="" >> "%RAW_APPS_FILE%" echo !APP_NAME!
        )
    )
)

REM Сортируем и удаляем дубликаты через PowerShell (с запасным вариантом через sort)
powershell -NoProfile -Command "if (Test-Path '%RAW_APPS_FILE%') { Get-Content '%RAW_APPS_FILE%' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' } | Sort-Object -Unique | Set-Content -Encoding UTF8 '%APPS_FILE%' }" >nul 2>&1
if not exist "%APPS_FILE%" (
    if exist "%RAW_APPS_FILE%" sort "%RAW_APPS_FILE%" > "%APPS_FILE%"
)

set /a APPS_COUNT=0
if exist "%APPS_FILE%" (
    for /f "usebackq delims=" %%p in ("%APPS_FILE%") do set /a APPS_COUNT+=1
)

call :log "[Установленные программы]"
call :log "Найдено уникальных записей в реестре (x64 и x86): !APPS_COUNT!"
if !APPS_COUNT! GTR 0 (
    for /f "usebackq delims=" %%p in ("%APPS_FILE%") do call :log "  - %%p"
) else (
    call :log "  Список программ пуст или не удалось прочитать ветки реестра."
)
call :log_empty

REM --- 6. Рекомендации по недостающему базовому ПО ---
echo Выполняется анализ базового офисного ПО...
call :log "[Рекомендации: базовое офисное ПО]"
call :log "Обоснование набора: для стандартного рабочего места важны текстовый/офисный пакет, браузер, просмотр PDF, архиватор и антивирус."
call :log_empty

call :check_base_category "Офисный пакет / текстовый редактор" "Не обнаружен офисный пакет или редактор документов. Для работы с документами рекомендуется установить LibreOffice, МойОфис или Microsoft Office." "Office LibreOffice OpenOffice МойОфис"
call :check_base_category "Браузер" "Не обнаружен сторонний браузер. Примечание: Microsoft Edge входит в состав Windows по умолчанию и не является показателем ручной настройки рабочего места; рекомендуется проверить наличие Chrome, Firefox или Яндекс Браузера." "Chrome Firefox Edge Яндекс"
call :check_base_category "Программа для чтения PDF" "Не обнаружена программа для чтения PDF. Для просмотра документов рекомендуется установить SumatraPDF, Foxit PDF Reader или Adobe Acrobat Reader." "Acrobat Foxit SumatraPDF"
call :check_base_category "Архиватор" "Не обнаружен архиватор. Для работы с архивами и вложениями в почте рекомендуется установить 7-Zip или WinRAR." "7-Zip WinRAR WinZip"
call :check_base_category "Антивирусная защита" "Не обнаружен антивирус или средство защиты. Проверьте состояние Windows Defender либо установите согласованное антивирусное решение (например, Kaspersky, ESET или Dr.Web)." "Defender Kaspersky ESET Dr.Web"
call :log_empty

REM --- 7. Рекомендации по излишнему ПО (подлежит проверке) ---
echo Выполняется проверка на ПО, не относящееся к базовым офисным задачам...
call :log "[Рекомендации: ПО, не относящееся к базовым офисным задачам]"
call :log "Важно: вывод носит рекомендательный характер и не является командой на удаление. Часть программ могла быть установлена по согласованию или для спецзадач — решение принимает администратор."
call :log_empty

call :check_unwanted_group "Игровое ПО и игровые платформы" "Steam Epic Games GOG Origin Ubisoft Battle.net Riot game gaming"
call :check_unwanted_group "Торрент-клиенты и файлообменные программы" "torrent uTorrent BitTorrent qBittorrent Vuze"
call :check_unwanted_group "Мессенджеры и приложения для общения" "Discord Telegram WhatsApp Viber Skype"
call :check_unwanted_group "Инструменты для развлечений и оформления" "Wallpaper Engine OBS Soundpad VLC Winamp"
call :log_empty

REM --- 8. Итог и очистка временных файлов ---
call :log "[Итог проверки]"
call :log "Проверено категорий базового ПО: !CHECKED_CATS!"
call :log "Выдано рекомендаций: !RECS_COUNT!"
call :log "Файл отчёта сохранён: !REPORT_FILE!"

if exist "%RAW_APPS_FILE%" del /f /q "%RAW_APPS_FILE%" >nul 2>&1
if exist "%APPS_FILE%" del /f /q "%APPS_FILE%" >nul 2>&1

echo.
pause
endlocal
exit /b 0

REM ============================================================
REM Подпрограмма :log — выводит текст на экран и пишет в отчёт
REM ============================================================
:log
set "MSG=%~1"
echo !MSG!
>> "!REPORT_FILE!" echo !MSG!
exit /b

REM ============================================================
REM Подпрограмма :log_empty — выводит пустую строку без echo
REM ============================================================
:log_empty
echo(
>> "!REPORT_FILE!" echo(
exit /b

REM ============================================================
REM Подпрограмма :check_base_category
REM Аргументы: %~1 = категория, %~2 = текст рекомендации, %~3 = список признаков
REM ============================================================
:check_base_category
set /a CHECKED_CATS+=1
set "CAT_NAME=%~1"
set "CAT_ADVICE=%~2"
set "CAT_KEYWORDS=%~3"
set "FOUND_MATCH="

if exist "!APPS_FILE!" (
    for %%K in (!CAT_KEYWORDS!) do (
        for /f "usebackq delims=" %%M in (`findstr /I /C:"%%K" "!APPS_FILE!" 2^>nul`) do (
            if not defined FOUND_MATCH (
                set "FOUND_MATCH=%%M"
            ) else (
                set "FOUND_MATCH=!FOUND_MATCH!, %%M"
            )
        )
    )
)

if defined FOUND_MATCH (
    call :log "[OK] !CAT_NAME!: найдено (!FOUND_MATCH!)."
) else (
    set /a RECS_COUNT+=1
    call :log "[РЕКОМЕНДАЦИЯ] !CAT_NAME!: !CAT_ADVICE!"
)
exit /b

REM ============================================================
REM Подпрограмма :check_unwanted_group
REM Аргументы: %~1 = название группы, %~2 = признаки через пробел
REM ============================================================
:check_unwanted_group
set "GRP_NAME=%~1"
set "GRP_KEYWORDS=%~2"
set "FOUND_ITEMS="

if exist "!APPS_FILE!" (
    for %%K in (!GRP_KEYWORDS!) do (
        for /f "usebackq delims=" %%M in (`findstr /I /C:"%%K" "!APPS_FILE!" 2^>nul`) do (
            echo !FOUND_ITEMS! | findstr /I /C:"%%M" >nul 2>&1
            if errorlevel 1 (
                if not defined FOUND_ITEMS (
                    set "FOUND_ITEMS=%%M"
                ) else (
                    set "FOUND_ITEMS=!FOUND_ITEMS!; %%M"
                )
            )
        )
    )
)

if defined FOUND_ITEMS (
    set /a RECS_COUNT+=1
    call :log "[ПРОВЕРИТЬ] !GRP_NAME!: не относится к базовым офисным задачам и подлежит проверке -> !FOUND_ITEMS!"
) else (
    call :log "[ОК] !GRP_NAME!: совпадений не обнаружено."
)
exit /b
