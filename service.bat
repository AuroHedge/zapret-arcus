@echo off
set "LOCAL_VERSION=1.0.0"
set "BASE_VERSION=2.0.0"

:: External commands
if "%~1"=="status_zapret" (
    setlocal EnableDelayedExpansion
    call :test_service zapret soft
    call :tcp_enable
    exit /b
)

if "%~1"=="check_updates" (
    if defined NO_UPDATE_CHECK exit /b

    if exist "%~dp0utils\check_updates.enabled" (
        if not "%~2"=="soft" (
            start /b service check_updates soft
        ) else (
            call :service_check_updates soft
        )
    )

    exit /b
)

if "%~1"=="load_game_filter" (
    call :game_switch_status
    exit /b
)

if "%~1"=="load_youtube_ws" (
    call :youtube_ws_status
    exit /b
)

if "%~1"=="load_user_lists" (
    call :load_user_lists
    exit /b
)

if "%~1"=="run_strategy" (
    call :run_strategy "%~2"
    exit /b
)

if "%1"=="admin" (
    call :check_command chcp
    call :check_command find
    call :check_command findstr
    call :check_command netsh
    
    call :load_user_lists

    echo Started with admin rights
) else (
    call :check_extracted
    call :check_command powershell

    echo Requesting admin rights...
    powershell -NoProfile -Command "Start-Process 'cmd.exe' -ArgumentList '/c \"\"%~f0\" admin\"' -Verb RunAs"
    exit
)


:: MENU ================================
setlocal EnableDelayedExpansion
title ZAPRET ARCUS SERVICE MANAGER v!LOCAL_VERSION!
:menu

call :tui_busy_start "LOADING MENU" "zapret" "Reading the current settings and service state"
call :ipset_switch_status
call :game_switch_status
call :youtube_ws_status
call :check_updates_switch_status
call :get_strategy_name
call :tui_busy_stop

set "GameFilterTone=off"
if /i not "%GameFilterMode%"=="disabled" set "GameFilterTone=ok"
set "IPsetTone=off"
if /i "%IPsetStatus%"=="loaded" set "IPsetTone=ok"
if /i "%IPsetStatus%"=="any" set "IPsetTone=warn"
set "CheckUpdatesTone=off"
if /i "%CheckUpdatesStatus%"=="enabled" set "CheckUpdatesTone=ok"
set "YoutubeWSTone=off"
if /i not "%YoutubeWSMode%"=="disabled" set "YoutubeWSTone=ok"

set "menu_subtitle=v!LOCAL_VERSION!"
if defined CurrentStrategy set "menu_subtitle=!menu_subtitle!  -  !CurrentStrategy!"

set "TUI_VIEW_FILE="
call :tui_writemenu "ZAPRET ARCUS SERVICE MANAGER" "!menu_subtitle!"
>>"%TUI_MENU_FILE%" echo #banner 2
call :tui_section "SERVICE"
sc query "zapret" >nul 2>&1
if errorlevel 1 (
    call :tui_row install "Install Service" "not installed" warn
) else (
    call :tui_row install "Reinstall Service" "installed" ok
)
call :tui_row remove "Remove Services" "" none
call :tui_row status "Check Status" "" none
call :tui_sep
call :tui_section "SETTINGS"
call :tui_row game "Game Filter" "!GameFilterStatus!" "!GameFilterTone!"
call :tui_row ipset "IPSet Filter" "!IPsetStatus!" "!IPsetTone!"
call :tui_row updates_check "Auto-Update Check" "!CheckUpdatesStatus!" "!CheckUpdatesTone!"
call :tui_row youtube_ws "YouTube WS" "!YoutubeWSMode!" "!YoutubeWSTone!"
call :tui_row replace_fakes "Replace Active Fakes" "" none
call :tui_sep
call :tui_section "UPDATES"
call :tui_row ipset_update "Update IPSet List" "" none
call :tui_row hosts_update "Update Hosts File" "" none
call :tui_row check_updates "Check for Updates" "" none
call :tui_sep
call :tui_section "TOOLS"
call :tui_row diagnostics "Run Diagnostics" "" none
call :tui_row run_tests "Run Tests" "" none
call :tui_sep
call :tui_row exit "Exit" "" none

call :tui_menu "!TUI_MENU_FILE!"
set "TUI_CHOICE=!errorlevel!"
del /f /q "!TUI_MENU_FILE!" >nul 2>&1

if "!TUI_CHOICE!"=="0" goto service_install
if "!TUI_CHOICE!"=="1" goto service_remove
if "!TUI_CHOICE!"=="2" goto service_status
if "!TUI_CHOICE!"=="3" goto game_switch
if "!TUI_CHOICE!"=="4" goto ipset_switch
if "!TUI_CHOICE!"=="5" goto check_updates_switch
if "!TUI_CHOICE!"=="6" goto youtube_ws_switch
if "!TUI_CHOICE!"=="7" goto replace_active_fakes
if "!TUI_CHOICE!"=="8" goto ipset_update
if "!TUI_CHOICE!"=="9" goto hosts_update
if "!TUI_CHOICE!"=="10" goto service_check_updates
if "!TUI_CHOICE!"=="11" goto service_diagnostics
if "!TUI_CHOICE!"=="12" goto run_tests
if "!TUI_CHOICE!"=="13" exit /b
exit /b


:: RUN STRATEGY (embedded) ==============
:run_strategy
setlocal EnableDelayedExpansion
set "rs_name=%~1"
if not defined rs_name exit /b 1
if /i "!rs_name:~-4!"==".bat" set "rs_name=!rs_name:~0,-4!"
call :load_strategy_names
set "rs_num="
for /l %%N in (1,1,24) do if not defined rs_num if /i "!rs_name!"=="!file%%N!" set "rs_num=%%N"
if not defined rs_num exit /b 1
set "SNAME=!file%rs_num%!"

chcp 65001 > nul
cd /d "%~dp0"
call "%~f0" status_zapret
call "%~f0" check_updates
call "%~f0" load_game_filter
call "%~f0" load_youtube_ws
call "%~f0" load_user_lists
echo:

set "TUI_VIEW_FILE="
set "BIN=%~dp0bin\"
set "LISTS=%~dp0lists\"
set "LUA=%~dp0lua\"
cd /d %BIN%
goto :strat_body_%rs_num%


:load_strategy_names
set "count=0"
call :add_strategy_name "general (ALT)"
call :add_strategy_name "general (ALT2)"
call :add_strategy_name "general (ALT3)"
call :add_strategy_name "general (ALT4)"
call :add_strategy_name "general (ALT5)"
call :add_strategy_name "general (ALT6)"
call :add_strategy_name "general (ALT7)"
call :add_strategy_name "general (ALT8)"
call :add_strategy_name "general (ALT9)"
call :add_strategy_name "general (ALT10)"
call :add_strategy_name "general (ALT11)"
call :add_strategy_name "general (ALT12)"
call :add_strategy_name "general (ALT13)"
call :add_strategy_name "general (ALT14)"
call :add_strategy_name "general (EXP)"
call :add_strategy_name "general (FAKE TLS AUTO ALT)"
call :add_strategy_name "general (FAKE TLS AUTO ALT2)"
call :add_strategy_name "general (FAKE TLS AUTO ALT3)"
call :add_strategy_name "general (FAKE TLS AUTO ALT4)"
call :add_strategy_name "general (FAKE TLS AUTO)"
call :add_strategy_name "general (SIMPLE FAKE ALT)"
call :add_strategy_name "general (SIMPLE FAKE ALT2)"
call :add_strategy_name "general (SIMPLE FAKE)"
call :add_strategy_name "general"
exit /b 0

:add_strategy_name
set /a count+=1
set "file!count!=%~1"
exit /b 0


:: LOAD USER LISTS =====================
:load_user_lists
set "LISTS_PATH=%~dp0lists\"

if not exist "%LISTS_PATH%ipset-exclude-user.txt" (
    echo 203.0.113.113/32>"%LISTS_PATH%ipset-exclude-user.txt"
)
if not exist "%LISTS_PATH%list-general-user.txt" (
    echo # Never leave this file empty>"%LISTS_PATH%list-general-user.txt"
    echo domain.example.abc>>"%LISTS_PATH%list-general-user.txt"
)
if not exist "%LISTS_PATH%list-exclude-user.txt" (
    echo domain.example.abc>"%LISTS_PATH%list-exclude-user.txt"
)

exit /b


:: TCP ENABLE ==========================
:tcp_enable
chcp 437 > nul
netsh interface tcp show global | findstr /i "timestamps" | findstr /i "enabled" > nul || netsh interface tcp set global timestamps=enabled > nul 2>&1
exit /b


:: STATUS ==============================
:service_status
chcp 437 > nul
set "TUI_VIEW_FILE="
call :tui_writemenu "CHECK STATUS" "zapret"
set "TUI_VIEW_FILE=!TUI_MENU_FILE!"

call :tui_busy_start "CHECKING STATUS" "zapret" "Reading the service state and bypass status"
sc query "zapret" >nul 2>&1
if !errorlevel!==0 (
    for /f "tokens=2*" %%A in ('reg query "HKLM\System\CurrentControlSet\Services\zapret" /v zapret-discord-youtube 2^>nul') do (
        set "tui_tmp=Service strategy installed from "%%B"."
        call :tui_text tui_tmp
    )
)
set "tui_tmp="
call :tui_text tui_tmp
call :test_service zapret
call :test_service WinDivert

set "BIN_PATH=%~dp0bin\"
if not exist "%BIN_PATH%\*.sys" (
    set "tui_tmp=WinDivert64.sys file NOT found."
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

tasklist /FI "IMAGENAME eq winws2.exe" | find /I "winws2.exe" > nul
if !errorlevel!==0 (
    set "tui_tmp=Bypass (winws2.exe) is RUNNING."
    call :tui_text tui_tmp
) else (
    set "tui_tmp=Bypass (winws2.exe) is NOT running."
    call :tui_text tui_tmp
)
call :tui_busy_stop

call :tui_pause_view
del /f /q "!TUI_MENU_FILE!" >nul 2>&1
goto menu


:test_service
set "ServiceName=%~1"
set "ServiceStatus="

for /f "tokens=3 delims=: " %%A in ('sc query "%ServiceName%" ^| findstr /i "STATE"') do set "ServiceStatus=%%A"
set "ServiceStatus=%ServiceStatus: =%"

if "%ServiceStatus%"=="RUNNING" (
    if "%~2"=="soft" (
        echo "%ServiceName%" is ALREADY RUNNING as service, use "service.bat" and choose "Remove Services" first if you want to run standalone bat.
        pause
        exit /b
    ) else (
        set "tui_tmp="%ServiceName%" service is RUNNING."
        call :tui_text tui_tmp
    )
) else if "%ServiceStatus%"=="STOP_PENDING" (
    set "tui_tmp=%ServiceName% is STOP_PENDING, that may be caused by a conflict with another bypass. Run Diagnostics to try to fix conflicts"
    call :tui_text tui_tmp
) else if not "%~2"=="soft" (
    set "tui_tmp="%ServiceName%" service is NOT running."
    call :tui_text tui_tmp
)

exit /b


:: REMOVE ==============================
:service_remove
chcp 65001 > nul
set "TUI_VIEW_FILE="
call :tui_writemenu "REMOVE SERVICES" "Removing the zapret services"
set "TUI_VIEW_FILE=!TUI_MENU_FILE!"

call :tui_busy_start "REMOVE SERVICES" "zapret" "Stopping and removing zapret and WinDivert services"
set SRVCNAME=zapret
sc query "!SRVCNAME!" >nul 2>&1
if !errorlevel!==0 (
    net stop %SRVCNAME% >nul 2>&1
    sc delete %SRVCNAME% >nul 2>&1
) else (
    set "tui_tmp=Service "%SRVCNAME%" is not installed."
    call :tui_text tui_tmp
)

tasklist | findstr /I /L /C:"winws.exe" /C:"winws2.exe" > nul
if !errorlevel!==0 (
    taskkill /IM winws.exe /IM winws2.exe /F > nul 2>&1
)

sc query "WinDivert" >nul 2>&1
if !errorlevel!==0 (
    net stop "WinDivert" >nul 2>&1

    sc query "WinDivert" >nul 2>&1
    if !errorlevel!==0 (
        sc delete "WinDivert" >nul 2>&1
    )
)
net stop "WinDivert14" >nul 2>&1
sc delete "WinDivert14" >nul 2>&1
call :tui_busy_stop

call :tui_pause_view
del /f /q "!TUI_MENU_FILE!" >nul 2>&1
goto menu


:: INSTALL =============================
:service_install
chcp 437 > nul

:: Main
cd /d "%~dp0"
set "BIN_PATH=%~dp0bin\"
set "LISTS_PATH=%~dp0lists\"

:: Embedded strategies (same order as the former general*.bat picker)
call :load_strategy_names

set "install_subtitle=Choose a strategy to register as the zapret service"
if defined CurrentStrategy set "install_subtitle=!CurrentStrategy!"

:: Load the last health check results (utils\check_strategies.ps1) as row badges.
set "health_file=%~dp0utils\strategy_health.txt"
for /l %%N in (1,1,!count!) do (
    set "hbadge%%N="
    set "htone%%N="
)
if exist "!health_file!" (
    for /f "usebackq tokens=1,2,3 delims=|" %%A in ("!health_file!") do (
        for /l %%N in (1,1,!count!) do (
            if /i "%%A"=="!file%%N!" (
                set "hbadge%%N=%%B"
                set "htone%%N=%%C"
            )
        )
    )
)

set "TUI_VIEW_FILE="
call :tui_writemenu "INSTALL SERVICE - PICK STRATEGY" "!install_subtitle!"
call :tui_row check_health "Check Health" "YouTube + Discord" info
call :tui_sep
for /l %%N in (1,1,!count!) do call :tui_row "file%%N" "!file%%N!" "!hbadge%%N!" "!htone%%N!"

call :tui_menu "!TUI_MENU_FILE!"
set "install_index=!errorlevel!"

if "!install_index!"=="0" (
    set "health_progress=%TEMP%\zapret_health_progress.txt"
    del /f /q "!health_progress!" >nul 2>&1
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0utils\tui.ps1" -Scan "!health_progress!" -Menu "!TUI_MENU_FILE!"
    del /f /q "!health_progress!" >nul 2>&1
    del /f /q "!TUI_MENU_FILE!" >nul 2>&1
    goto service_install
)
del /f /q "!TUI_MENU_FILE!" >nul 2>&1

:: Esc / Q / Backspace returns count+1 (the Back sentinel): go back.
set /a back_index=count+1
if "!install_index!"=="!back_index!" goto menu

set "choice=!install_index!"
set "SNAME=!file%choice%!"
if not defined SNAME goto menu

:: Parsing args from the embedded strategy body
call :tui_busy_start "INSTALLING SERVICE" "!SNAME!" "Parsing the strategy and registering the zapret service"
call :game_switch_status
call :youtube_ws_status
set "args=--chdir"
set "capture=0"
set QUOTE="

set "body_label=:strat_body_!choice!"
for /f "usebackq tokens=*" %%a in ("%~f0") do (
    set "line=%%a"
    if !capture!==0 (
        if /i "!line!"=="!body_label!" set "capture=1"
    ) else if !capture!==1 (
        set "line=!line:*winws2.exe"=!"
        if "!line:~-1!"=="^" (
            set "line=!line:~0,-1!"
        ) else (
            set "capture=2"
        )
        if "!line:~0,1!"==" " set "line=!line:~1!"
        if "!line:~-1!"==" " set "line=!line:~0,-1!"

        set "line=!line:%%BIN%%=.\!"
        set "line=!line:%%LISTS%%=..\lists\!"
        set "line=!line:%%LUA%%=..\lua\!"
        set "line=!line:%%GameFilter%%=%GameFilter%!"
        set "line=!line:%%GameFilterTCP%%=%GameFilterTCP%!"
        set "line=!line:%%GameFilterUDP%%=%GameFilterUDP%!"
        set "line=!line:%%YoutubeWSOptions%%=%YoutubeWSOptions%!"
        set "line=!line:%%YoutubeWSProfile%%=%YoutubeWSProfile%!"
        set "args=!args! !line!"
    )
)

if not !capture!==2 (
    call :tui_busy_stop
    set "TUI_VIEW_FILE="
    set "tui_tmp=Could not read the winws2 command for "!SNAME!"."
    call :tui_text tui_tmp
    call :tui_pause
    goto menu
)
set "ARGS=!args:%QUOTE%=\%QUOTE%!"
call :tui_busy_stop

:: Creating service with parsed args
call :tcp_enable

set "TUI_VIEW_FILE="
echo Final args: !ARGS!
set SRVCNAME=zapret

call :tui_busy_start "INSTALLING SERVICE" "!SNAME!" "Creating the zapret service, this may take a moment"
net stop %SRVCNAME% >nul 2>&1
sc delete %SRVCNAME% >nul 2>&1
sc create %SRVCNAME% binPath= "\"!BIN_PATH!winws2.exe\" !ARGS!" DisplayName= "zapret" start= auto
sc description %SRVCNAME% "Zapret DPI bypass software"
sc start %SRVCNAME%
set "filename=!file%choice%!"
reg add "HKLM\System\CurrentControlSet\Services\zapret" /v zapret-discord-youtube /t REG_SZ /d "!filename!" /f
call :tui_busy_stop

call :tui_pause
goto menu


:: CHECK UPDATES =======================
:service_check_updates
chcp 437 > nul

:: Set current version and URLs
set "GITHUB_VERSION_URL=https://api.github.com/repos/AuroHedge/zapret-arcus/releases/latest"
set "GITHUB_RELEASE_URL=https://github.com/AuroHedge/zapret-arcus/releases/tag/"
set "GITHUB_DOWNLOAD_URL=https://github.com/AuroHedge/zapret-arcus/releases/latest"

set "TUI_VIEW_FILE="
if not "%1"=="soft" (
    call :tui_writemenu "CHECK FOR UPDATES" "Installed: v!LOCAL_VERSION!"
    set "TUI_VIEW_FILE=!TUI_MENU_FILE!"
)

:: Get the latest version from GitHub
if not "%1"=="soft" call :tui_busy_start "CHECK FOR UPDATES" "Installed: v!LOCAL_VERSION! (zapret !BASE_VERSION!)" "Fetching the latest version from GitHub"
for /f "delims=" %%A in ('powershell -NoProfile -Command "$r = Invoke-RestMethod -Uri \"%GITHUB_VERSION_URL%\" -Headers @{\"User-Agent\"=\"zapret-arcus\";\"Accept\"=\"application/vnd.github+json\"} -TimeoutSec 8; $r.tag_name" 2^>nul') do set "GITHUB_VERSION=%%A"
if not "%1"=="soft" call :tui_busy_stop

:: Error handling
if not defined GITHUB_VERSION (
    set "tui_tmp=Warning: failed to fetch the latest version. This warning does not affect the operation of zapret"
    call :tui_text tui_tmp
    if "%1"=="soft" (
        exit /b
    )
    timeout /T 9 /nobreak >nul 2>&1
    call :tui_pause_view
    del /f /q "!TUI_MENU_FILE!" >nul 2>&1
    goto menu
)

:: Version comparison
if "%LOCAL_VERSION%"=="%GITHUB_VERSION%" (
    set "tui_tmp=Latest version installed: %LOCAL_VERSION%"
    call :tui_text tui_tmp
    if "%1"=="soft" exit 
    call :tui_pause_view
    del /f /q "!TUI_MENU_FILE!" >nul 2>&1
    goto menu
) 

set "tui_tmp=New version available: %GITHUB_VERSION%"
call :tui_text tui_tmp
set "tui_tmp=Release page: %GITHUB_RELEASE_URL%%GITHUB_VERSION%"
call :tui_text tui_tmp
set "tui_tmp="
call :tui_text tui_tmp
set "tui_tmp="
call :tui_text tui_tmp
set "tui_tmp=Opening the download page..."
call :tui_text tui_tmp
start "" "%GITHUB_DOWNLOAD_URL%"

if "%1"=="soft" exit 
call :tui_pause_view
del /f /q "!TUI_MENU_FILE!" >nul 2>&1
goto menu


:: DIAGNOSTICS =========================
:service_diagnostics
chcp 437 > nul
set "TUI_VIEW_FILE="
call :tui_writemenu "DIAGNOSTICS" "Checking your system"
set "TUI_VIEW_FILE=!TUI_MENU_FILE!"

call :tui_busy_start "DIAGNOSTICS" "Checking your system" "Running the system checks, this can take a while"

:: Zapret path
set "tui_tmp=Zapret is installed in: '%~dp0'"
call :tui_text tui_tmp
set "tui_tmp="
call :tui_text tui_tmp

:: Base Filtering Engine
sc query BFE | findstr /I "RUNNING" > nul
if !errorlevel!==0 (
    set "tui_tmp=Base Filtering Engine check passed"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=[X] Base Filtering Engine is not running. This service is required for zapret to work"
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

:: Proxy check
set "proxyEnabled=0"
set "proxyServer="

for /f "tokens=2*" %%A in ('reg query "HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings" /v ProxyEnable 2^>nul ^| findstr /i "ProxyEnable"') do (
    if "%%B"=="0x1" set "proxyEnabled=1"
)

if !proxyEnabled!==1 (
    for /f "tokens=2*" %%A in ('reg query "HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings" /v ProxyServer 2^>nul ^| findstr /i "ProxyServer"') do (
        set "proxyServer=%%B"
    )
    
    set "tui_tmp=[?] System proxy is enabled: !proxyServer!"
    call :tui_text tui_tmp
    set "tui_tmp=Make sure it's valid or disable it if you don't use a proxy"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=Proxy check passed"
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

:: TCP timestamps check
netsh interface tcp show global | findstr /i "timestamps" | findstr /i "enabled" > nul
if !errorlevel!==0 (
    set "tui_tmp=TCP timestamps check passed"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=[?] TCP timestamps are disabled. Enabling timestamps..."
    call :tui_text tui_tmp
    netsh interface tcp set global timestamps=enabled > nul 2>&1
    if !errorlevel!==0 (
        set "tui_tmp=TCP timestamps successfully enabled"
        call :tui_text tui_tmp
    ) else (
        set "tui_tmp=[X] Failed to enable TCP timestamps"
        call :tui_text tui_tmp
    )
)
set "tui_tmp="
call :tui_text tui_tmp

:: AdguardSvc.exe
tasklist /FI "IMAGENAME eq AdguardSvc.exe" | find /I "AdguardSvc.exe" > nul
if !errorlevel!==0 (
    set "tui_tmp=[X] Adguard process found. Adguard may cause problems with Discord"
    call :tui_text tui_tmp
    set "tui_tmp=https://github.com/Flowseal/zapret-discord-youtube/issues/417"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=Adguard check passed"
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

:: Killer
sc query | findstr /I "Killer" > nul
if !errorlevel!==0 (
    set "tui_tmp=[X] Killer services found. Killer conflicts with zapret"
    call :tui_text tui_tmp
    set "tui_tmp=https://github.com/Flowseal/zapret-discord-youtube/issues/2512#issuecomment-2821119513"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=Killer check passed"
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

:: Intel Connectivity Network Service
sc query | findstr /I "Intel" | findstr /I "Connectivity" | findstr /I "Network" > nul
if !errorlevel!==0 (
    set "tui_tmp=[X] Intel Connectivity Network Service found. It conflicts with zapret"
    call :tui_text tui_tmp
    set "tui_tmp=https://github.com/ValdikSS/GoodbyeDPI/issues/541#issuecomment-2661670982"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=Intel Connectivity check passed"
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

:: Check Point
set "checkpointFound=0"
sc query | findstr /I "TracSrvWrapper" > nul
if !errorlevel!==0 (
    set "checkpointFound=1"
)

sc query | findstr /I "EPWD" > nul
if !errorlevel!==0 (
    set "checkpointFound=1"
)

if !checkpointFound!==1 (
    set "tui_tmp=[X] Check Point services found. Check Point conflicts with zapret"
    call :tui_text tui_tmp
    set "tui_tmp=Try to uninstall Check Point"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=Check Point check passed"
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

:: SmartByte
sc query | findstr /I "SmartByte" > nul
if !errorlevel!==0 (
    set "tui_tmp=[X] SmartByte services found. SmartByte conflicts with zapret"
    call :tui_text tui_tmp
    set "tui_tmp=Try to uninstall or disable SmartByte through services.msc"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=SmartByte check passed"
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

:: Cyrillic path
powershell -NoProfile -Command "if ('%~dp0' -match '[\u0430-\u044F\u0410-\u042F\u0451\u0401]') { exit 0 } else { exit 1 }"
if !errorlevel!==0 (
    set "tui_tmp=[?] The path where Zapret is installed contains Cyrillic characters"
    call :tui_text tui_tmp
    set "tui_tmp=If bypass doesn't work, try to move Zapret to another directory, for example in C:\zapret"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=Cyrillic path check passed"
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

:: OneDrive
if defined OneDrive (
    set "cur=%~dp0"
    echo(!cur!\ | findstr /I /C:"!OneDrive!\\" > nul
    if !errorlevel!==0 (
        set "tui_tmp=[X] Zapret is installed in a OneDrive folder"
        call :tui_text tui_tmp
        set "tui_tmp=If bypass doesn't work, try to move Zapret to another directory, for example in C:\zapret"
        call :tui_text tui_tmp
    ) else (
        set "tui_tmp=OneDrive check passed"
        call :tui_text tui_tmp
    )
) else (
    set "tui_tmp=OneDrive check passed"
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

:: WinDivert64.sys file
set "BIN_PATH=%~dp0bin\"
if not exist "%BIN_PATH%\*.sys" (
    set "tui_tmp=WinDivert64.sys file NOT found."
    call :tui_text tui_tmp
    set "tui_tmp="
    call :tui_text tui_tmp
)

:: VPN
set "VPN_SERVICES="
sc query | findstr /I "VPN HappService" > nul
if !errorlevel!==0 (
    for /f "tokens=2 delims=:" %%A in ('sc query ^| findstr /I "VPN HappService"') do (
        if not defined VPN_SERVICES (
            set "VPN_SERVICES=!VPN_SERVICES!%%A"
        ) else (
            set "VPN_SERVICES=!VPN_SERVICES!,%%A"
        )
    )
    set "tui_tmp=[?] VPN services found:!VPN_SERVICES!. Some VPNs can conflict with zapret"
    call :tui_text tui_tmp
    set "tui_tmp=Make sure that all VPNs are disabled"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=VPN check passed"
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

:: DNS
set "dohfound=0"
for /f "delims=" %%a in ('powershell -NoProfile -Command "Get-ChildItem -Recurse -Path 'HKLM:System\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters\' | Get-ItemProperty | Where-Object { $_.DohFlags -gt 0 } | Measure-Object | Select-Object -ExpandProperty Count"') do (
    if %%a gtr 0 (
        set "dohfound=1"
    )
)
if !dohfound!==0 (
    set "tui_tmp=[?] Make sure you have configured secure DNS in a browser with some non-default DNS service provider,"
    call :tui_text tui_tmp
    set "tui_tmp=If you use Windows 11 you can configure encrypted DNS in the Settings to hide this warning"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=Secure DNS check passed"
    call :tui_text tui_tmp
)
set "tui_tmp="
call :tui_text tui_tmp

:: Hosts file check
set "hostsFile=%SystemRoot%\System32\drivers\etc\hosts"
if exist "%hostsFile%" (
    set "yt_found=0"
    >nul 2>&1 findstr /I "youtube.com" "%hostsFile%" && set "yt_found=1"
    >nul 2>&1 findstr /I "youtu.be" "%hostsFile%" && set "yt_found=1"
    if !yt_found!==1 (
        set "tui_tmp=[?] Your hosts file contains entries for youtube.com or youtu.be. This may cause problems with YouTube access"
        call :tui_text tui_tmp
    )
)

:: WinDivert conflict
tasklist /FI "IMAGENAME eq winws2.exe" | find /I "winws2.exe" > nul
set "winws_running=!errorlevel!"

sc query "WinDivert" | findstr /I "RUNNING STOP_PENDING" > nul
set "windivert_running=!errorlevel!"

if !winws_running! neq 0 if !windivert_running!==0 (
    set "tui_tmp=[?] winws2.exe is not running but WinDivert service is active. Attempting to delete WinDivert..."
    call :tui_text tui_tmp
    
    net stop "WinDivert" >nul 2>&1
    sc delete "WinDivert" >nul 2>&1
    sc query "WinDivert" >nul 2>&1
    if !errorlevel!==0 (
        set "tui_tmp=[X] Failed to delete WinDivert. Checking for conflicting services..."
        call :tui_text tui_tmp
        
        set "conflicting_services=GoodbyeDPI"
        set "found_conflict=0"
        
        for %%s in (!conflicting_services!) do (
            sc query "%%s" >nul 2>&1
            if !errorlevel!==0 (
                set "tui_tmp=[?] Found conflicting service: %%s. Stopping and removing..."
                call :tui_text tui_tmp
                net stop "%%s" >nul 2>&1
                sc delete "%%s" >nul 2>&1
                if !errorlevel!==0 (
                    set "tui_tmp=Successfully removed service: %%s"
                    call :tui_text tui_tmp
                ) else (
                    set "tui_tmp=[X] Failed to remove service: %%s"
                    call :tui_text tui_tmp
                )
                set "found_conflict=1"
            )
        )
        
        if !found_conflict!==0 (
            set "tui_tmp=[X] No conflicting services found. Check manually if any other bypass is using WinDivert."
            call :tui_text tui_tmp
        ) else (
            set "tui_tmp=[?] Attempting to delete WinDivert again..."
            call :tui_text tui_tmp

            net stop "WinDivert" >nul 2>&1
            sc delete "WinDivert" >nul 2>&1
            sc query "WinDivert" >nul 2>&1
            if !errorlevel! neq 0 (
                set "tui_tmp=WinDivert successfully deleted after removing conflicting services"
                call :tui_text tui_tmp
            ) else (
                set "tui_tmp=[X] WinDivert still cannot be deleted. Check manually if any other bypass is using WinDivert."
                call :tui_text tui_tmp
            )
        )
    ) else (
        set "tui_tmp=WinDivert successfully removed"
        call :tui_text tui_tmp
    )
    
    set "tui_tmp="
    call :tui_text tui_tmp
)

:: Conflicting bypasses
set "conflicting_services=GoodbyeDPI discordfix_zapret winws1 winws2"
set "found_any_conflict=0"
set "found_conflicts="

for %%s in (!conflicting_services!) do (
    sc query "%%s" >nul 2>&1
    if !errorlevel!==0 (
        if "!found_conflicts!"=="" (
            set "found_conflicts=%%s"
        ) else (
            set "found_conflicts=!found_conflicts! %%s"
        )
        set "found_any_conflict=1"
    )
)

call :tui_busy_stop

if !found_any_conflict!==1 (
    set "tui_tmp=[X] Conflicting bypass services found: !found_conflicts!"
    call :tui_text tui_tmp
    call :tui_confirm "REMOVE CONFLICTS?" "Conflicting bypass services found: !found_conflicts!"
    if !errorlevel!==0 (
        call :tui_busy_start "REMOVING CONFLICTS" "zapret" "Stopping and removing conflicting services"
        for %%s in (!found_conflicts!) do (
            set "tui_tmp=Stopping and removing service: %%s"
            call :tui_text tui_tmp
            net stop "%%s" >nul 2>&1
            sc delete "%%s" >nul 2>&1
            if !errorlevel!==0 (
                set "tui_tmp=Successfully removed service: %%s"
                call :tui_text tui_tmp
            ) else (
                set "tui_tmp=[X] Failed to remove service: %%s"
                call :tui_text tui_tmp
            )
        )

        net stop "WinDivert" >nul 2>&1
        sc delete "WinDivert" >nul 2>&1
        net stop "WinDivert14" >nul 2>&1
        sc delete "WinDivert14" >nul 2>&1
        call :tui_busy_stop
    )
    set "tui_tmp="
    call :tui_text tui_tmp
)

:: Discord cache clearing
call :tui_confirm "CLEAR DISCORD CACHE?" "Discord cache (Stable, PTB, Canary, Development)"
if !errorlevel!==0 (
    call :tui_busy_start "CLEARING DISCORD CACHE" "Discord" "Closing Discord and removing the cache folders"
    set "discordFound=0"
    if exist "%APPDATA%\discord\" (
        set "discordFound=1"
        call :clear_discord_cache "Discord.exe" "Discord" "%APPDATA%\discord"
    )
    if exist "%APPDATA%\discordptb\" (
        set "discordFound=1"
        call :clear_discord_cache "DiscordPTB.exe" "Discord PTB" "%APPDATA%\discordptb"
    )
    if exist "%APPDATA%\discordcanary\" (
        set "discordFound=1"
        call :clear_discord_cache "DiscordCanary.exe" "Discord Canary" "%APPDATA%\discordcanary"
    )
    if exist "%APPDATA%\discorddevelopment\" (
        set "discordFound=1"
        call :clear_discord_cache "DiscordDevelopment.exe" "Discord Development" "%APPDATA%\discorddevelopment"
    )
    if !discordFound! equ 0 (
        set "tui_tmp=Discord installations were not found"
        call :tui_text tui_tmp
    )
    set "discordFound="
    set "tui_tmp="
    call :tui_text tui_tmp
    call :tui_busy_stop
)

call :tui_pause_view
del /f /q "!TUI_MENU_FILE!" >nul 2>&1
goto menu


:: GAME SWITCH ========================
:game_switch_status
chcp 437 > nul

set "gameFlagFile=%~dp0utils\game_filter.enabled"
set "GameFilterMode=disabled"
set "GameFilterTCPRange=1024-65535"
set "GameFilterUDPRange=1024-65535"
set "GameFilterStatus=disabled"
set "GameFilter=12"
set "GameFilterTCP=12"
set "GameFilterUDP=12"

if not exist "%gameFlagFile%" exit /b

set "GameFilterTCPCandidate="
set "GameFilterUDPCandidate="
for /f "usebackq tokens=1,* delims==" %%A in ("%gameFlagFile%") do (
    if /i "%%A"=="mode" set "GameFilterMode=%%B"
    if /i "%%A"=="all" set "GameFilterMode=all"
    if /i "%%A"=="udp" (
        if "%%B"=="" (set "GameFilterMode=udp") else set "GameFilterUDPCandidate=%%B"
    )
    if /i "%%A"=="tcp" (
        if "%%B"=="" (set "GameFilterMode=tcp") else set "GameFilterTCPCandidate=%%B"
    )
)

call :validate_game_filter_range "%GameFilterTCPCandidate%"
if defined ValidatedGameFilterRange set "GameFilterTCPRange=%ValidatedGameFilterRange%"
call :validate_game_filter_range "%GameFilterUDPCandidate%"
if defined ValidatedGameFilterRange set "GameFilterUDPRange=%ValidatedGameFilterRange%"

if /i "%GameFilterMode%"=="all" (
    set "GameFilterStatus=enabled (TCP and UDP)"
    set "GameFilter=%GameFilterTCPRange%"
    set "GameFilterTCP=%GameFilterTCPRange%"
    set "GameFilterUDP=%GameFilterUDPRange%"
) else if /i "%GameFilterMode%"=="tcp" (
    set "GameFilterStatus=enabled (TCP)"
    set "GameFilter=%GameFilterTCPRange%"
    set "GameFilterTCP=%GameFilterTCPRange%"
    set "GameFilterUDP=12"
) else if /i "%GameFilterMode%"=="udp" (
    set "GameFilterStatus=enabled (UDP)"
    set "GameFilter=%GameFilterUDPRange%"
    set "GameFilterTCP=12"
    set "GameFilterUDP=%GameFilterUDPRange%"
) else (
    set "GameFilterMode=disabled"
)
exit /b


:game_switch
chcp 437 > nul
call :game_switch_status

set "gModeDisabledBadge="
set "gModeAllBadge="
set "gModeTcpBadge="
set "gModeUdpBadge="
set "gModeDisabledTone=none"
set "gModeAllTone=none"
set "gModeTcpTone=none"
set "gModeUdpTone=none"
if /i "%GameFilterMode%"=="disabled" (
    set "gModeDisabledBadge=current"
    set "gModeDisabledTone=off"
)
if /i "%GameFilterMode%"=="all" (
    set "gModeAllBadge=current"
    set "gModeAllTone=ok"
)
if /i "%GameFilterMode%"=="tcp" (
    set "gModeTcpBadge=current"
    set "gModeTcpTone=info"
)
if /i "%GameFilterMode%"=="udp" (
    set "gModeUdpBadge=current"
    set "gModeUdpTone=info"
)

set "TUI_VIEW_FILE="
call :tui_writemenu "GAME FILTER" "TCP !GameFilterTCPRange!  /  UDP !GameFilterUDPRange!"
call :tui_section "MODE"
call :tui_row disable "Disable" "!gModeDisabledBadge!" "!gModeDisabledTone!"
call :tui_row all "TCP and UDP" "!gModeAllBadge!" "!gModeAllTone!"
call :tui_row tcp "TCP" "!gModeTcpBadge!" "!gModeTcpTone!"
call :tui_row udp "UDP" "!gModeUdpBadge!" "!gModeUdpTone!"
call :tui_sep
call :tui_section "PORTS"
call :tui_row port_tcp "Change TCP port range" "%GameFilterTCPRange%" none
call :tui_row port_udp "Change UDP port range" "%GameFilterUDPRange%" none
call :tui_row port_all "Change TCP and UDP port ranges" "" none

call :tui_menu "!TUI_MENU_FILE!"
set "GameFilterChoice=!errorlevel!"
del /f /q "!TUI_MENU_FILE!" >nul 2>&1

if "!GameFilterChoice!"=="0" (
    set "GameFilterMode=disabled"
) else if "!GameFilterChoice!"=="1" (
    set "GameFilterMode=all"
) else if "!GameFilterChoice!"=="2" (
    set "GameFilterMode=tcp"
) else if "!GameFilterChoice!"=="3" (
    set "GameFilterMode=udp"
) else if "!GameFilterChoice!"=="4" (
    call :change_game_filter_range tcp
) else if "!GameFilterChoice!"=="5" (
    call :change_game_filter_range udp
) else if "!GameFilterChoice!"=="6" (
    call :change_game_filter_range all
) else (
    goto menu
)

call :save_game_filter_settings
set "TUI_VIEW_FILE="
call :tui_notice "GAME FILTER" "Restart the zapret to apply the changes"
goto game_switch


:change_game_filter_range
set "GameFilterRangeInput="
set "TUI_VIEW_FILE="
call :tui_writemenu "CHANGE PORTS" "Changing ports for %~1"
set "tui_tmp=Changing ports for %~1 (example: 1024-1934,1936-65535, default: 1024-65535)"
call :tui_set_label tui_tmp
call :tui_set_hint "Enter Confirm  Esc Back"
set "TUI_RESULT_FILE=%TEMP%\zapret_prompt_%RANDOM%%RANDOM%.txt"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0utils\tui.ps1" -Prompt "!TUI_MENU_FILE!" > "!TUI_RESULT_FILE!"
set "tui_prompt_rc=!errorlevel!"
del /f /q "!TUI_MENU_FILE!" >nul 2>&1
if not "!tui_prompt_rc!"=="0" (
    if exist "!TUI_RESULT_FILE!" del /f /q "!TUI_RESULT_FILE!" >nul 2>&1
    exit /b
)
for /f "usebackq delims=" %%L in ("!TUI_RESULT_FILE!") do set "GameFilterRangeInput=%%L"
if exist "!TUI_RESULT_FILE!" del /f /q "!TUI_RESULT_FILE!" >nul 2>&1
if not defined GameFilterRangeInput exit /b
call :validate_game_filter_range "%GameFilterRangeInput%"
if not defined ValidatedGameFilterRange (
    call :tui_notice "INVALID INPUT" "Invalid input. Please enter valid ports/ranges."
    goto game_switch
)

if /i "%~1"=="tcp" set "GameFilterTCPRange=%ValidatedGameFilterRange%"
if /i "%~1"=="udp" set "GameFilterUDPRange=%ValidatedGameFilterRange%"
if /i "%~1"=="all" (
    set "GameFilterTCPRange=%ValidatedGameFilterRange%"
    set "GameFilterUDPRange=%ValidatedGameFilterRange%"
)
exit /b


:validate_game_filter_range
set "ValidatedGameFilterRange="
setlocal EnableDelayedExpansion
set "GameFilterRangeToValidate=%~1"
set "GameFilterRangeToValidate=!GameFilterRangeToValidate: =!"
if not defined GameFilterRangeToValidate exit /b
for %%A in ("!GameFilterRangeToValidate:,=" "!") do (
    call :gf_validate_item "%%~A"
    if not defined GameFilterRangeItemValid exit /b
)
endlocal & set "ValidatedGameFilterRange=%GameFilterRangeToValidate%"
exit /b


:gf_validate_item
set "GameFilterRangeItemValid="
setlocal EnableDelayedExpansion
set "GameFilterRangeItem=%~1"

echo(!GameFilterRangeItem!| findstr /r /x /c:"[1-9][0-9]*" /c:"[1-9][0-9]*-[1-9][0-9]*" > nul || exit /b
for /f "tokens=1,2 delims=-" %%A in ("!GameFilterRangeItem!") do (
    set "GameFilterRangeStart=%%A"
    set "GameFilterRangeEnd=%%B"
)
if not defined GameFilterRangeEnd set "GameFilterRangeEnd=!GameFilterRangeStart!"

if not "!GameFilterRangeStart:~5,1!"=="" exit /b
if not "!GameFilterRangeEnd:~5,1!"=="" exit /b
set /a GameFilterRangeStartNumber=GameFilterRangeStart, GameFilterRangeEndNumber=GameFilterRangeEnd
if !GameFilterRangeStartNumber! gtr 65535 exit /b
if !GameFilterRangeEndNumber! gtr 65535 exit /b
if !GameFilterRangeStartNumber! gtr !GameFilterRangeEndNumber! exit /b

endlocal & set "GameFilterRangeItemValid=1"
exit /b


:save_game_filter_settings
>"%gameFlagFile%" (
    echo mode=%GameFilterMode%
    echo tcp=%GameFilterTCPRange%
    echo udp=%GameFilterUDPRange%
)
exit /b


:: YOUTUBE WS ===========================
:youtube_ws_status
set "YoutubeWSFile=%~dp0utils\youtube_ws.enabled"
set "YoutubeWSRequestedMode="
set "YoutubeWSMode="
set "YoutubeWSModeCount=0"
set "YoutubeWSOptions="
set "YoutubeWSProfile="

for /f "tokens=2 delims==" %%A in ('findstr /i /r /x /c:"mode=[a-z][a-z0-9-]*" "%YoutubeWSFile%" 2^>nul') do set "YoutubeWSRequestedMode=%%A"
if not exist "%YoutubeWSFile%" set "YoutubeWSRequestedMode=ws-disorder"

:: Mode name, ClientHello actions, optional global argument.
call :youtube_ws_mode disabled
call :youtube_ws_mode ws-fake "--lua-desync=fake:blob=gz:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=5 --lua-desync=multidisorder:pos=1,midsld:ip_id=zero" "--blob=gz:0x00000000"
call :youtube_ws_mode ws-disorder "--lua-desync=multidisorder:pos=1,midsld-1:ip_id=zero"
call :youtube_ws_mode ws-disorder2 "--lua-desync=multidisorder:pos=1,sld+2,midsld+2,endhost-3:ip_id=zero"

if not exist "%YoutubeWSFile%" call :save_youtube_ws_settings
if /i "%YoutubeWSMode%"=="disabled" exit /b 0

:: Both launch paths resolve these Lua files from bin.
set "YoutubeWSOptions=--wf-tcp-empty=1 --ipcache-hostname=1 --lua-init=@"..\lua\wssize-compensate.lua" --lua-init=@"..\lua\wssize-retry.lua""
if defined YoutubeWSExtra set "YoutubeWSOptions=%YoutubeWSOptions% %YoutubeWSExtra%"
set "YoutubeWSProfile=--name=GooglevideoWS --filter-tcp=443 --hostlist-domains=googlevideo.com --payload=all --in-range=-s1 --lua-desync=wssize_first_retry --lua-desync=wssize_compensate --in-range=x --lua-desync=wssize:wsize=1:scale=1 --payload=tls_client_hello %YoutubeWSActions% --new"
exit /b 0


:youtube_ws_mode
set /a YoutubeWSModeCount+=1
set "YoutubeWSMode%YoutubeWSModeCount%=%~1"
if /i not "%YoutubeWSRequestedMode%"=="%~1" (
    if defined YoutubeWSMode exit /b 0
    if /i not "%~1"=="disabled" exit /b 0
)
set "YoutubeWSMode=%~1"
set "YoutubeWSActions=%~2"
set "YoutubeWSExtra=%~3"
exit /b 0


:youtube_ws_switch
call :youtube_ws_status

set "TUI_VIEW_FILE="
call :tui_writemenu "YOUTUBE WS" "Current: !YoutubeWSMode!"
call :tui_section "MODE"
for /l %%N in (1,1,!YoutubeWSModeCount!) do (
    set "wsRowBadge="
    set "wsRowTone=none"
    if /i "!YoutubeWSMode%%N!"=="!YoutubeWSMode!" set "wsRowBadge=current"
    if /i "!YoutubeWSMode%%N!"=="disabled" (
        set "wsRowTone=off"
    ) else if /i "!YoutubeWSMode%%N!"=="!YoutubeWSMode!" (
        set "wsRowTone=ok"
    )
    call :tui_row "ws%%N" "!YoutubeWSMode%%N!" "!wsRowBadge!" "!wsRowTone!"
)

call :tui_menu "!TUI_MENU_FILE!"
set "YoutubeWSChoice=!errorlevel!"
del /f /q "!TUI_MENU_FILE!" >nul 2>&1

if "!YoutubeWSChoice!"=="!YoutubeWSModeCount!" goto menu
set /a wsPick=YoutubeWSChoice+1
set "YoutubeWSMode="
for /l %%N in (1,1,!YoutubeWSModeCount!) do if "!wsPick!"=="%%N" set "YoutubeWSMode=!YoutubeWSMode%%N!"
if not defined YoutubeWSMode goto menu
call :save_youtube_ws_settings
if errorlevel 1 (
    set "tui_tmp=Could not save the YouTube WS setting"
    call :tui_text tui_tmp
) else (
    set "tui_tmp=Restart the strategy or reinstall the service to apply the change"
    call :tui_text tui_tmp
)
call :tui_pause
goto menu


:save_youtube_ws_settings
> "%YoutubeWSFile%" (echo mode=%YoutubeWSMode%) || exit /b 1
exit /b 0


:: CHECK UPDATES SWITCH =================
:check_updates_switch_status
chcp 437 > nul

set "checkUpdatesFlag=%~dp0utils\check_updates.enabled"

if exist "%checkUpdatesFlag%" (
    set "CheckUpdatesStatus=enabled"
) else (
    set "CheckUpdatesStatus=disabled"
)
exit /b


:check_updates_switch
chcp 437 > nul
call :check_updates_switch_status

if not exist "%checkUpdatesFlag%" (
    set "tui_tmp=Enabling check updates..."
    call :tui_text tui_tmp
    echo ENABLED > "%checkUpdatesFlag%"
) else (
    set "tui_tmp=Disabling check updates..."
    call :tui_text tui_tmp
    del /f /q "%checkUpdatesFlag%"
)

call :tui_pause
goto menu


:: REPLACE ACTIVE FAKES =================
:replace_active_fakes
chcp 437 > nul

set "BIN_PATH=%~dp0bin\"
set "fake_count=0"
set "fake_type="
set "fake_number="
set "discord_hash="
set "game_hash="
set "current_discord_fake=(not found)"
set "current_game_fake=(not found)"
set "TUI_VIEW_FILE="

if not exist "%BIN_PATH%" (
    set "tui_tmp=Error: bin folder not found."
    call :tui_text tui_tmp
    call :tui_pause
    goto menu
)

pushd "%BIN_PATH%"
call :tui_busy_start "REPLACE ACTIVE FAKES" "bin" "Reading the active fake files and computing their hashes"
for /f "tokens=1,2,3 delims=|" %%A in ('powershell -NoProfile -Command "foreach ($item in @(@{Name='ACTIVE_DISCORD_UDP.bin'; Label='ACTIVE_DISCORD'},@{Name='ACTIVE_GAME_UDP.bin'; Label='ACTIVE_GAME'})) { if (Test-Path -LiteralPath $item.Name) { Write-Output ($item.Label + [char]124 + $item.Label + [char]124 + (Get-FileHash -LiteralPath $item.Name -Algorithm SHA256).Hash) } }; $files = @(Get-ChildItem -LiteralPath . -File -Filter '*.bin'); foreach ($file in $files) { if ($file.BaseName -notlike 'ACTIVE_*') { Write-Output ('FAKE' + [char]124 + $file.BaseName + [char]124 + (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash) } }"') do (
    if "%%A"=="ACTIVE_DISCORD" (
        set "discord_hash=%%C"
    ) else if "%%A"=="ACTIVE_GAME" (
        set "game_hash=%%C"
    ) else if "%%A"=="FAKE" (
        set /a fake_count+=1
        set "fake_file!fake_count!=%BIN_PATH%%%B.bin"
        set "fake_name!fake_count!=%%B"
        set "fake_hash!fake_count!=%%C"
    )
)
popd
call :tui_busy_stop

if !fake_count! EQU 0 (
    set "tui_tmp=No .bin files were found in the bin folder."
    call :tui_text tui_tmp
    call :tui_pause
    goto menu
)

for /l %%N in (1,1,!fake_count!) do (
    if defined discord_hash if /i "!fake_hash%%N!"=="!discord_hash!" set "current_discord_fake=!fake_name%%N!"
    if defined game_hash if /i "!fake_hash%%N!"=="!game_hash!" set "current_game_fake=!fake_name%%N!"
)

:replace_active_fakes_prompt
set "TUI_VIEW_FILE="
call :tui_writemenu "REPLACE ACTIVE FAKES" "Step 1 of 2: pick the fake type to replace"
call :tui_section "FAKE TYPES"
call :tui_row 1 "Discord UDP" "current: !current_discord_fake!" none
call :tui_row 2 "GameFilter UDP" "current: !current_game_fake!" none

call :tui_menu "!TUI_MENU_FILE!"
set "replace_pick=!errorlevel!"
del /f /q "!TUI_MENU_FILE!" >nul 2>&1

if "!replace_pick!"=="2" goto menu
set "fake_type="
if "!replace_pick!"=="0" set "fake_type=1"
if "!replace_pick!"=="1" set "fake_type=2"
if not defined fake_type goto menu

if "!fake_type!"=="1" set "replaceTypeLabel=Discord UDP"
if "!fake_type!"=="2" set "replaceTypeLabel=GameFilter UDP"

call :tui_writemenu "REPLACE ACTIVE FAKES" "Step 2 of 2: pick the replacement for !replaceTypeLabel!"
call :tui_section "FAKE FILES"
for /l %%N in (1,1,!fake_count!) do (
    set "fakeRowBadge="
    if "!fake_type!"=="1" if /i "!fake_name%%N!"=="!current_discord_fake!" set "fakeRowBadge=current"
    if "!fake_type!"=="2" if /i "!fake_name%%N!"=="!current_game_fake!" set "fakeRowBadge=current"
    call :tui_row "fake%%N" "!fake_name%%N!" "!fakeRowBadge!" none
)

call :tui_menu "!TUI_MENU_FILE!"
set "replace_pick=!errorlevel!"
del /f /q "!TUI_MENU_FILE!" >nul 2>&1

if "!replace_pick!"=="!fake_count!" goto replace_active_fakes_prompt
set /a fake_number=replace_pick+1

set "active_file="
if "!fake_type!"=="1" (
    set "active_file=%BIN_PATH%ACTIVE_DISCORD_UDP.bin"
) else if "!fake_type!"=="2" (
    set "active_file=%BIN_PATH%ACTIVE_GAME_UDP.bin"
) else (
    set "tui_tmp=Invalid fake type."
    call :tui_text tui_tmp
    call :tui_pause
    goto replace_active_fakes_prompt
)

set "source_file="
for /l %%N in (1,1,!fake_count!) do if "%%N"=="!fake_number!" set "source_file=!fake_file%%N!"
if not defined source_file (
    set "tui_tmp=Invalid fake file number."
    call :tui_text tui_tmp
    call :tui_pause
    goto replace_active_fakes_prompt
)

call :tui_busy_start "REPLACE ACTIVE FAKES" "!replaceTypeLabel!" "Copying the selected fake file over the active one"
del /f /q "!active_file!" >nul 2>&1
copy /y "!source_file!" "!active_file!" >nul
call :tui_busy_stop
if errorlevel 1 (
    set "tui_tmp=Failed to replace the active fake file."
    call :tui_text tui_tmp
) else (
    set "tui_tmp=Active fake file replaced successfully."
    call :tui_text tui_tmp
    for /l %%N in (1,1,!fake_count!) do if "%%N"=="!fake_number!" (
        if "!fake_type!"=="1" set "current_discord_fake=!fake_name%%N!"
        if "!fake_type!"=="2" set "current_game_fake=!fake_name%%N!"
    )
)
call :tui_pause
goto replace_active_fakes_prompt


:: IPSET SWITCH =======================
:ipset_switch_status
chcp 437 > nul

set "listFile=%~dp0lists\ipset-all.txt"
for /f %%i in ('type "%listFile%" 2^>nul ^| find /c /v ""') do set "lineCount=%%i"

if !lineCount!==0 (
    set "IPsetStatus=any"
) else (
    findstr /C:"203.0.113.113/32" "%listFile%" >nul
    if !errorlevel!==0 (
        set "IPsetStatus=none"
    ) else (
        set "IPsetStatus=loaded"
    )
)
exit /b


:ipset_switch
chcp 437 > nul
set "TUI_VIEW_FILE="

set "listFile=%~dp0lists\ipset-all.txt"
set "backupFile=%listFile%.backup"

if "%IPsetStatus%"=="loaded" (
    set "tui_tmp=Switching to none mode..."
    call :tui_text tui_tmp
    
    if not exist "%backupFile%" (
        ren "%listFile%" "ipset-all.txt.backup"
    ) else (
        del /f /q "%backupFile%"
        ren "%listFile%" "ipset-all.txt.backup"
    )
    
    >"%listFile%" (
        echo 203.0.113.113/32
    )
    
) else if "%IPsetStatus%"=="none" (
    set "tui_tmp=Switching to any mode..."
    call :tui_text tui_tmp
    
    >"%listFile%" (
        rem Creating empty file
    )
    
) else if "%IPsetStatus%"=="any" (
    set "tui_tmp=Switching to loaded mode..."
    call :tui_text tui_tmp
    
    if exist "%backupFile%" (
        del /f /q "%listFile%"
        ren "%backupFile%" "ipset-all.txt"
    ) else (
        set "tui_tmp=Error: no backup to restore. Update list from service menu first"
        call :tui_text tui_tmp
        call :tui_pause
        goto menu
    )
    
)

call :tui_pause
goto menu


:: IPSET UPDATE =======================
:ipset_update
chcp 437 > nul
set "TUI_VIEW_FILE="

set "listFile=%~dp0lists\ipset-all.txt"
set "url=https://raw.githubusercontent.com/Flowseal/zapret-discord-youtube/refs/heads/main/.service/ipset-service.txt"

call :ipset_switch_status
if /i not "!IPsetStatus!"=="loaded" (
    set "tui_tmp=[WARNING] A successful update will reset the IPSet filter from '!IPsetStatus!' to 'loaded'."
    call :tui_text tui_tmp
    set "tui_tmp="
    call :tui_text tui_tmp
)

set "tui_tmp=Updating ipset-all..."
call :tui_text tui_tmp

call :tui_busy_start "UPDATING IPSET LIST" "ipset-all" "Downloading the fresh ipset list from GitHub"
if exist "%SystemRoot%\System32\curl.exe" (
    curl --version | find "libcurl/7" >nul
    if !errorlevel!==0 (
        curl --ssl-no-revoke -L -f -o "%listFile%" "%url%"
    ) else (
        curl --ssl-revoke-best-effort -L -f -o "%listFile%" "%url%"
    )
) else (
    powershell -NoProfile -Command ^
        "$url = '%url%';" ^
        "$out = '%listFile%';" ^
        "$dir = Split-Path -Parent $out;" ^
        "if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null };" ^
        "$res = Invoke-WebRequest -Uri $url -TimeoutSec 10 -UseBasicParsing;" ^
        "if ($res.StatusCode -eq 200) { $res.Content | Out-File -FilePath $out -Encoding UTF8 } else { exit 1 }"
)
call :tui_busy_stop

set "tui_tmp=Finished"
call :tui_text tui_tmp

call :tui_pause
goto menu


:: HOSTS UPDATE =======================
:hosts_update
chcp 437 > nul
set "TUI_VIEW_FILE="

set "hostsFile=%SystemRoot%\System32\drivers\etc\hosts"
set "hostsUrl=https://raw.githubusercontent.com/Flowseal/zapret-discord-youtube/refs/heads/main/.service/hosts"
set "tempFile=%TEMP%\zapret_hosts.txt"
set "needsUpdate=0"

set "cacheBuster=%RANDOM%%RANDOM%%RANDOM%"
set "requestUrl=%hostsUrl%?t=%cacheBuster%"

set "tui_tmp=Checking hosts file..."
call :tui_text tui_tmp

call :tui_busy_start "UPDATING HOSTS FILE" "hosts" "Downloading the hosts file from GitHub"
if exist "%SystemRoot%\System32\curl.exe" (
    curl -L -s -f -o "%tempFile%" "%requestUrl%"
) else (
    powershell -NoProfile -Command ^
        "$url = '%requestUrl%';" ^
        "$out = '%tempFile%';" ^
        "$res = Invoke-WebRequest -Uri $url -TimeoutSec 10 -UseBasicParsing;" ^
        "if ($res.StatusCode -eq 200) { $res.Content | Out-File -FilePath $out -Encoding UTF8 } else { exit 1 }"
)
call :tui_busy_stop
if not exist "%tempFile%" (
    set "tui_tmp=Failed to download hosts file from repository"
    call :tui_text tui_tmp
    set "tui_tmp=Copy hosts file manually from %hostsUrl%"
    call :tui_text tui_tmp
    call :tui_pause
    goto menu
)

set "firstLine="
set "lastLine="
for /f "usebackq delims=" %%a in ("%tempFile%") do (
    if not defined firstLine (
        set "firstLine=%%a"
    )
    set "lastLine=%%a"
)

findstr /C:"!firstLine!" "%hostsFile%" >nul 2>&1
if !errorlevel! neq 0 (
    set "tui_tmp=First line from repository not found in hosts file"
    call :tui_text tui_tmp
    set "needsUpdate=1"
)

findstr /C:"!lastLine!" "%hostsFile%" >nul 2>&1
if !errorlevel! neq 0 (
    set "tui_tmp=Last line from repository not found in hosts file"
    call :tui_text tui_tmp
    set "needsUpdate=1"
)

if "%needsUpdate%"=="1" (
    set "tui_tmp="
    call :tui_text tui_tmp
    set "tui_tmp=Hosts file needs to be updated"
    call :tui_text tui_tmp
    set "tui_tmp=Please manually copy the content from the downloaded file to your hosts file"
    call :tui_text tui_tmp
    
    start notepad "%tempFile%"
    explorer /select,"%hostsFile%"
) else (
    set "tui_tmp=Hosts file is up to date"
    call :tui_text tui_tmp
    if exist "%tempFile%" del /f /q "%tempFile%"
)

set "tui_tmp="
call :tui_text tui_tmp
call :tui_pause
goto menu


:: RUN TESTS =============================
:run_tests
chcp 437 >nul
set "TUI_VIEW_FILE="

:: Require PowerShell 3.0+
call :tui_busy_start "RUN TESTS" "zapret" "Checking that PowerShell is available"
powershell -NoProfile -Command "if ($PSVersionTable -and $PSVersionTable.PSVersion -and $PSVersionTable.PSVersion.Major -ge 3) { exit 0 } else { exit 1 }" >nul 2>&1
call :tui_busy_stop
if %errorLevel% neq 0 (
    echo PowerShell 3.0 or newer is required.
    echo Please upgrade PowerShell and rerun this script.
    echo.
    call :tui_pause
    goto menu
)

set "tui_tmp=Starting configuration tests in PowerShell window..."
call :tui_text tui_tmp
set "tui_tmp="
call :tui_text tui_tmp
start "" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0utils\test zapret.ps1"
call :tui_pause
goto menu


:: Get strategy name
:get_strategy_name
set "CurrentStrategy="
for /f "tokens=2*" %%A in ('reg query "HKLM\System\CurrentControlSet\Services\zapret" /v zapret-discord-youtube 2^>nul') do set "CurrentStrategy=Strategy: %%B"
exit /b


:: TUI HELPERS =========================
:tui_menu
:: Usage: call :tui_menu <menu-file>
:: Returns the 0-based index of the chosen selectable row in ERRORLEVEL.
set "TUI_SCRIPT=%~dp0utils\tui.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TUI_SCRIPT%" -Menu "%~1"
exit /b %errorlevel%

:tui_pause
:: "Press any key" prompt; no-op when input or output is redirected.
set "TUI_SCRIPT=%~dp0utils\tui.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TUI_SCRIPT%" -Key
exit /b 0

:tui_view
:: Usage: call :tui_view <view-file>
set "TUI_SCRIPT=%~dp0utils\tui.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TUI_SCRIPT%" -View "%~1"
exit /b 0

:tui_pause_view
:: Shows the pending view file (if any) and waits for a key.
if defined TUI_VIEW_FILE (
    call :tui_view "!TUI_VIEW_FILE!"
)
set "TUI_VIEW_FILE="
exit /b 0

:tui_notice
:: Usage: call :tui_notice "<title>" "<message>"
:: Shows a framed message screen and waits for a key.
set "TUI_VIEW_FILE="
call :tui_writemenu "%~1" ""
set "TUI_VIEW_FILE=!TUI_MENU_FILE!"
set "tui_tmp=%~2"
call :tui_text tui_tmp
call :tui_pause_view
del /f /q "!TUI_MENU_FILE!" >nul 2>&1
exit /b 0

:tui_confirm
:: Usage: call :tui_confirm "<title>" "<subtitle>"
:: Returns 0 = Yes, 1 = No in ERRORLEVEL.
set "TUI_SCRIPT=%~dp0utils\tui.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TUI_SCRIPT%" -Confirm -Title "%~1" -Subtitle "%~2"
exit /b %errorlevel%

:tui_writemenu
:: Writes a new menu definition file and sets TUI_MENU_FILE.
:: Usage: call :tui_writemenu "<title>" "<subtitle>"
:: Uses delayed variables: a ")" or "&" in the text is written literally.
set "TUI_MENU_FILE=%TEMP%\zapret_tui_%RANDOM%%RANDOM%.txt"
set "tui_title=%~1"
set "tui_subtitle=%~2"
>"!TUI_MENU_FILE!" echo #title !tui_title!
>>"!TUI_MENU_FILE!" echo #subtitle !tui_subtitle!
exit /b 0

:tui_set_label
:: Usage: call :tui_set_label <varName>
set "tui_label_text=!%~1!"
>>"!TUI_MENU_FILE!" echo #label !tui_label_text!
exit /b 0

:tui_set_hint
:: Usage: call :tui_set_hint "<text>"
set "tui_hint_text=%~1"
>>"!TUI_MENU_FILE!" echo #hint !tui_hint_text!
exit /b 0

:tui_section
:: Usage: call :tui_section "<name>"
set "tui_section_text=%~1"
>>"!TUI_MENU_FILE!" echo #section !tui_section_text!
exit /b 0

:tui_sep
>>"!TUI_MENU_FILE!" echo ---
exit /b 0

:tui_row
:: Usage: call :tui_row <key> "<label>" ["<badge>" ["<tone>"]]
:: The caret escapes keep "|" literal inside the redirection line.
>>"!TUI_MENU_FILE!" echo(%~1^|%~2^|%~3^|%~4
exit /b 0

:tui_text
:: Usage: call :tui_text <varName>
:: In a view screen (TUI_VIEW_FILE defined) appends a "#text" line; otherwise prints it.
:: Enables delayed expansion locally so it also works from the external subcommands (top block).
setlocal EnableDelayedExpansion
set "tui_line=!%~1!"
if defined TUI_VIEW_FILE (
    >>"!TUI_VIEW_FILE!" echo #text !tui_line!
) else (
    echo(!tui_line!
)
endlocal
exit /b 0
:tui_busy_start
:: Usage: call :tui_busy_start "<title>" "<subtitle>" "<message>"
:: Starts the framed loading screen in the background (interactive console only).
:: Piped / redirected runs do nothing (no extra output, no background process).
set "TUI_BUSY_MARK="
timeout /t 0 /nobreak >nul 2>&1
if errorlevel 1 exit /b 0
set "TUI_BUSY_TITLE=%~1"
set "TUI_BUSY_SUB=%~2"
set "TUI_BUSY_MSG=%~3"
if not defined TUI_BUSY_TITLE set "TUI_BUSY_TITLE=WORKING"
set "TUI_BUSY_MARK=%TEMP%\zapret_busy_%RANDOM%%RANDOM%.tmp"
start "" /b powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0utils\tui.ps1" -Busy 0 -StopAt "!TUI_BUSY_MARK!" -Title "!TUI_BUSY_TITLE!" -Subtitle "!TUI_BUSY_SUB!" -Message "!TUI_BUSY_MSG!"
exit /b 0

:tui_busy_stop
:: Signals the background loading screen to finish: creates the stop marker.
:: The screen itself clears the frame and deletes the marker; a slow-starting
:: screen sees the marker at startup and exits without drawing anything. The
:: wait below is short and bounded. If the marker is still there when it ends
:: it is left for the screen to consume (never deleted here, otherwise a screen
:: that starts later would draw over the next menu).
if not defined TUI_BUSY_MARK exit /b 0
> "!TUI_BUSY_MARK!" echo x
set /a TUI_BUSY_WAIT=0
:tui_busy_wait_loop
if not exist "!TUI_BUSY_MARK!" goto tui_busy_wait_done
if exist "!TUI_BUSY_MARK!.ack" goto tui_busy_wait_quiet
set /a TUI_BUSY_WAIT+=1
if !TUI_BUSY_WAIT! lss 60 goto tui_busy_wait_loop
goto tui_busy_wait_done
:tui_busy_wait_quiet
:: The screen exited without drawing (stdout redirected): drop the marker here.
del /f /q "!TUI_BUSY_MARK!" >nul 2>&1
:tui_busy_wait_done
del /f /q "!TUI_BUSY_MARK!.ack" >nul 2>&1
set "TUI_BUSY_MARK="
exit /b 0



:: Utility functions

:clear_discord_cache
setlocal EnableDelayedExpansion
set "discordProcess=%~1"
set "discordName=%~2"
set "discordCacheDir=%~3"
set "tui_tmp="

tasklist /FI "IMAGENAME eq !discordProcess!" 2>nul | findstr /I /C:"!discordProcess!" >nul
if !errorlevel! equ 0 (
    set "tui_tmp=!discordName! is running, closing..."
    call :tui_text tui_tmp
    taskkill /IM "!discordProcess!" /F >nul 2>&1
    if !errorlevel! equ 0 (
        set "tui_tmp=!discordName! was successfully closed"
        call :tui_text tui_tmp
    ) else (
        set "tui_tmp=Unable to close !discordName!"
        call :tui_text tui_tmp
    )
)

if exist "!discordCacheDir!\" (
    for %%d in ("Cache" "Code Cache" "GPUCache") do (
        set "dirPath=!discordCacheDir!\%%~d"
        if exist "!dirPath!\" (
            rd /s /q "!dirPath!" >nul 2>&1
            if exist "!dirPath!\" (
                set "tui_tmp=Failed to delete !dirPath!"
                call :tui_text tui_tmp
            ) else (
                set "tui_tmp=Successfully deleted !dirPath!"
                call :tui_text tui_tmp
            )
        ) else (
            set "tui_tmp=!dirPath! does not exist"
            call :tui_text tui_tmp
        )
    )
)

endlocal
exit /b

:check_command
where %1 >nul 2>&1
if %errorLevel% neq 0 (
    echo [ERROR] %1 not found in PATH
    echo Fix your PATH variable with instructions here https://github.com/Flowseal/zapret-discord-youtube/issues/7490
    pause
    exit /b 1
)
exit /b 0

:check_extracted
set "extracted=1"

if not exist "%~dp0bin\" set "extracted=0"

if "%extracted%"=="0" (
    echo Zapret must be extracted from archive first or bin folder not found for some reason
    pause
    exit
)
exit /b 0



:: STRATEGY 1 ==========================
:strat_body_1
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google2:repeats=4 ^
--lua-desync=fake:blob=quic_google3:repeats=1 ^
--lua-desync=send:repeats=1:dir=out ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--lua-desync=fake:blob=quic_google2:repeats=3 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_ts=-600000:ip_id=zero:repeats=5 ^
--lua-desync=fakedsplit:pos=1,sld+1,midsld+1:tcp_ts=-600000:nofake4:ip_id=zero:repeats=5 ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_ts=-600000:ip_id=zero:repeats=6 ^
--lua-desync=fakedsplit:pos=1,sld+1,midsld+1:tcp_ts=-600000:seqovl=620:nofake4:ip_id=zero:repeats=5 ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=6 ^
--lua-desync=fake:blob=tls_google2:tcp_ts=-600000:repeats=6 ^
--lua-desync=fakedsplit:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--lua-desync=fakedsplit:tcp_ts=-600000:repeats=6 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=6 ^
--lua-desync=fake:blob=tls_google2:tcp_ts=-600000:repeats=6 ^
--lua-desync=fakedsplit:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--lua-desync=fakedsplit:tcp_ts=-600000:repeats=6 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=6 ^
--lua-desync=fake:blob=tls_google2:tcp_ts=-600000:repeats=6 ^
--lua-desync=fakedsplit:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--lua-desync=fakedsplit:tcp_ts=-600000:repeats=6 ^
--payload=unknown ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=6:payload=all ^
--lua-desync=fake:blob=tls_google2:tcp_ts=-600000:repeats=6:payload=all ^
--lua-desync=fakedsplit:tcp_ts=-600000:repeats=6:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=12:payload=all
exit /b 0


:: STRATEGY 2 ==========================
:strat_body_2
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=multisplit:pos=2:seqovl=652:seqovl_pattern=tls_google ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=multisplit:pos=2:seqovl=652:seqovl_pattern=tls_google:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=multisplit:pos=2:seqovl=652:seqovl_pattern=tls_google ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=multisplit:pos=2:seqovl=652:seqovl_pattern=tls_google ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=all ^
--lua-desync=multisplit:pos=2:seqovl=652:seqovl_pattern=tls_google:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=12:payload=all
exit /b 0


:: STRATEGY 3 ==========================
:strat_body_3
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_ts=-600000 ^
--lua-desync=hostfakesplit:host=www.google.com:tcp_ts=-600000 ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_ts=-600000:ip_id=zero ^
--lua-desync=hostfakesplit:host=www.google.com:tcp_ts=-600000:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=ya.ru:tcp_ts=-600000 ^
--lua-desync=hostfakesplit:host=ya.ru:tcp_ts=-600000 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000 ^
--lua-desync=hostfakesplit:host=ya.ru:tcp_ts=-600000 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=ya.ru:tcp_ts=-600000 ^
--lua-desync=hostfakesplit:host=ya.ru:tcp_ts=-600000 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000 ^
--lua-desync=hostfakesplit:host=ya.ru:tcp_ts=-600000 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=ya.ru:tcp_ts=-600000 ^
--lua-desync=hostfakesplit:host=ya.ru:tcp_ts=-600000 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000 ^
--lua-desync=hostfakesplit:host=ya.ru:tcp_ts=-600000 ^
--payload=unknown ^
--lua-desync=fake:blob=tls_sferum:tls_mod=rnd,sni=ya.ru:tcp_ts=-600000:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 4 ==========================
:strat_body_4
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--blob=zero4:0x00000000 ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google2:repeats=2 ^
--lua-desync=fake:blob=quic_google3:repeats=1 ^
--lua-desync=udplen:increment=32:min=1200:max=1300 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=multisplit ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:ip_id=zero:repeats=11 ^
--lua-desync=fake:blob=tls_google3:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:ip_id=zero:repeats=6 ^
--lua-desync=multisplit:pos=1,sld,sld+3,endhost-1:seqovl=600:seqovl_pattern=tls_google3:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=fake:blob=tls_google:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=multisplit ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=multisplit ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=fake:blob=tls_google:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=multisplit ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=multisplit ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=fake:blob=tls_google:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=multisplit ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=multisplit ^
--payload=unknown ^
--lua-desync=fake:blob=stun:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6:payload=all ^
--lua-desync=fake:blob=tls_google:tcp_seq=1000:tcp_ack=-66000:tcp_ts_up:repeats=6:payload=all ^
--lua-desync=multisplit:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 5 ==========================
:strat_body_5
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--ipcache-hostname=1 ^
--ipcache-lifetime=86400 ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google2:repeats=5 ^
--lua-desync=fake:blob=quic_google3:repeats=1 ^
--lua-desync=udplen:increment=32:min=1200:max=1300 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--lua-desync=fake:blob=quic_google3:repeats=1 ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443,2053,2083,2087,2096,8443 ^
--hostlist="%LISTS%list-general.txt" --hostlist="%LISTS%list-general-user.txt" ^
--hostlist="%LISTS%list-google.txt" ^
--import=h ^
--lua-desync=syndata ^
--payload=tls_client_hello,http_req ^
--lua-desync=fake:blob=tls_google3:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=7 ^
--lua-desync=fake:blob=stun2:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=3 ^
--lua-desync=multidisorder:pos=1,midsld:ip_id=zero ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--lua-desync=syndata ^
--payload=all ^
--lua-desync=multidisorder:payload=all ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=14:payload=all
exit /b 0


:: STRATEGY 6 ==========================
:strat_body_6
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=all ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=12:payload=all
exit /b 0


:: STRATEGY 7 ==========================
:strat_body_7
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--lua-init=@"%LUA%quic-upgrade.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--lua-desync=quic_upgrade ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=multisplit:pos=2,sld+2,midsld+2,endhost-3:seqovl=600:seqovl_pattern=tls_google3 ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=multisplit:pos=2,sld+2,midsld+2,endhost-3:seqovl=600:seqovl_pattern=tls_google3:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=multisplit:pos=2,sld+2,midsld+2,endhost-3:seqovl=600:seqovl_pattern=tls_google3 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--lua-desync=syndata ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--lua-desync=syndata ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=12:payload=all
exit /b 0


:: STRATEGY 8 ==========================
:strat_body_8
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:ip_id=zero:repeats=6 ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--payload=unknown ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=12:payload=all
exit /b 0


:: STRATEGY 9 ==========================
:strat_body_9
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--blob=zero4:0x00000000 ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google2:repeats=4:ip_id=zero ^
--lua-desync=fake:blob=quic_google3:repeats=1:ip_id=zero ^
--lua-desync=send:repeats=1:dir=out:ip_id=zero ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=hostfakesplit:host=www.google.com:tcp_ts=-600000:repeats=4 ^
--new ^
--name="Googlevideo" ^
--filter-tcp=443 ^
--hostlist-domains=googlevideo.com ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_ts=-600000:ip_id=zero:repeats=11 ^
--lua-desync=multidisorder:pos=1,sld+2,midsld+2,endhost-3:ip_id=zero ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=hostfakesplit:host=www.google.com:tcp_ts=-600000:ip_id=zero:repeats=4 ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=hostfakesplit:host=ozon.ru:tcp_ts=-600000:tcp_md5:repeats=4 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=hostfakesplit:host=ozon.ru:tcp_ts=-600000:repeats=4 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=tls_client_hello,http_req ^
--lua-desync=hostfakesplit:host=ozon.ru:tcp_ts=-600000:repeats=4 ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=12:payload=all
exit /b 0


:: STRATEGY 10 ==========================
:strat_body_10
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:repeats=6 ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:ip_id=zero:repeats=6 ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun:tcp_ts=-600000:repeats=6 ^
--lua-desync=fake:blob=tls_4pda:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun:tcp_ts=-600000:repeats=6 ^
--lua-desync=fake:blob=tls_4pda:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun:tcp_ts=-600000:repeats=6 ^
--lua-desync=fake:blob=tls_4pda:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--payload=unknown ^
--lua-desync=fake:blob=stun:tcp_ts=-600000:repeats=6:payload=all ^
--lua-desync=fake:blob=tls_4pda:tcp_ts=-600000:repeats=6:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=12:payload=all
exit /b 0


:: STRATEGY 11 ==========================
:strat_body_11
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--blob=zero4:0x00000000 ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google2:repeats=4 ^
--lua-desync=fake:blob=quic_google3:repeats=1 ^
--lua-desync=udplen:increment=32:min=1200:max=1300 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=7 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=6 ^
--lua-desync=multisplit:pos=sld,sld+3,endhost-1:seqovl=600:seqovl_pattern=tls_google3:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=8 ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=11 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=8 ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=8 ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--payload=unknown ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=8:payload=all ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8:payload=all ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 12 ==========================
:strat_body_12
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=11 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery ^
--lua-desync=fake:blob=stun:repeats=3 ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=3 ^
--payload=stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=3 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=hostfakesplit:host=www.google.com:tcp_ts=-600000:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun:tcp_ts=-600000:repeats=8 ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=11 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun:tcp_ts=-600000:repeats=8 ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun:tcp_ts=-600000:repeats=8 ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--payload=unknown ^
--lua-desync=fake:blob=stun:tcp_ts=-600000:repeats=8:payload=all ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8:payload=all ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 13 ==========================
:strat_body_13
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--blob=zero4:0x00000000 ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--lua-init=@"%LUA%quic-upgrade.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=5 ^
--lua-desync=quic_upgrade ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=5 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:repeats=7 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="Googlevideo" ^
--filter-tcp=443 ^
--hostlist-domains=googlevideo.com ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_ts=-600000:ip_id=zero:repeats=11 ^
--lua-desync=fake:blob=tls_sochi_park:tls_mod=rnd,dupsid,sni=www.google.com:tcp_ts=-600000:repeats=4 ^
--lua-desync=multisplit:pos=1,sld+2,midsld+2,endhost-3:seqovl=717:seqovl_pattern=tls_google2:ip_id=zero ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=hostfakesplit:host=www.google.com:midhost=midsld-1:tcp_ts=-600000:ip_id=zero:repeats=4 ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_sochi_park:tcp_ts=-600000:repeats=5 ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=5 ^
--lua-desync=hostfakesplit:host=mail.ru:tcp_ts=-600000:repeats=5 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sochi_park:tcp_ts=-600000:repeats=5 ^
--lua-desync=hostfakesplit:host=mail.ru:tcp_ts=-600000:repeats=5 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=11 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_sochi_park:tcp_ts=-600000:repeats=5 ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=5 ^
--lua-desync=hostfakesplit:host=mail.ru:tcp_ts=-600000:repeats=5 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sochi_park:tcp_ts=-600000:repeats=5 ^
--lua-desync=hostfakesplit:host=mail.ru:tcp_ts=-600000:repeats=5 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_sochi_park:tcp_ts=-600000:repeats=5 ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=5 ^
--lua-desync=hostfakesplit:host=mail.ru:tcp_ts=-600000:repeats=5 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sochi_park:tcp_ts=-600000:repeats=5 ^
--lua-desync=hostfakesplit:host=mail.ru:tcp_ts=-600000:repeats=5 ^
--payload=unknown ^
--lua-desync=fake:blob=tls_sochi_park:tcp_ts=-600000:repeats=5:payload=all ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=5:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 14 ==========================
:strat_body_14
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--blob=zero4:0x00000000 ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google2:repeats=6 ^
--lua-desync=fake:blob=quic_google3:repeats=1 ^
--lua-desync=udplen:increment=32:min=1200:max=1300 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=quic_google2:repeats=5 ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=2 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=7 ^
--lua-desync=multidisorder:pos=1,midsld ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=7 ^
--lua-desync=multidisorder:pos=1,sld+2,midsld+2,endhost-3:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=fake:blob=stun2:tcp_seq=-10000:tcp_ack=-66000:repeats=3 ^
--lua-desync=fake:blob=tls_sochi_park:tcp_seq=-10000:tcp_ack=-66000:repeats=6 ^
--lua-desync=multidisorder:pos=1,midsld ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google2:repeats=6 ^
--lua-desync=fake:blob=quic_google3:repeats=1 ^
--lua-desync=udplen:increment=32:min=1200:max=1300 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=fake:blob=stun2:tcp_seq=-10000:tcp_ack=-66000:repeats=3 ^
--lua-desync=fake:blob=tls_sochi_park:tcp_seq=-10000:tcp_ack=-66000:repeats=6 ^
--lua-desync=multidisorder:pos=1,midsld ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=tls_client_hello,http_req ^
--lua-desync=fake:blob=tls_sochi_park:tcp_seq=-10000:tcp_ack=-66000:repeats=6 ^
--lua-desync=fake:blob=stun2:tcp_seq=-10000:tcp_ack=-66000:repeats=2 ^
--lua-desync=multidisorder:pos=1,midsld ^
--payload=unknown ^
--lua-desync=fake:blob=tls_sochi_park:tcp_seq=-10000:tcp_ack=-66000:repeats=5:payload=all ^
--lua-desync=fake:blob=stun2:tcp_seq=-10000:tcp_ack=-66000:repeats=5:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 15 ==========================
:strat_body_15
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--blob=zero4:0x00000000 ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--lua-init="zero256=string.rep(string.char(0),256)" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-l7=quic ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--import=i ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google2:repeats=4:ip_id=zero ^
--lua-desync=fake:blob=quic_google3:repeats=1:ip_id=zero ^
--lua-desync=send:repeats=1:dir=out:ip_id=zero ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun,unknown ^
--out-range=a ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=quic_google2:repeats=6 ^
--lua-desync=fake:blob=quic_google3:repeats=1 ^
--lua-desync=udplen:increment=32:min=1200:max=1300 ^
--out-range=-n4 ^
--payload=unknown ^
--lua-desync=fake:blob=quic_google2:repeats=6 ^
--lua-desync=fake:blob=quic_google3:repeats=1 ^
--lua-desync=udplen:increment=32:min=1200:max=1300 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="Googlevideo" ^
--filter-tcp=443 ^
--hostlist-domains=googlevideo.com ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_ts=-600000:ip_id=zero:repeats=11 ^
--lua-desync=fake:blob=tls_sferum:tls_mod=rnd,dupsid,sni=www.google.com:tcp_ts=-600000:repeats=4 ^
--lua-desync=multisplit:pos=2,sld+2,midsld+2,endhost-3:seqovl=717:seqovl_pattern=tls_google2:ip_id=zero ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=hostfakesplit:host=www.google.com:tcp_ts=-600000:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--import=i ^
--payload=tls_client_hello,http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=4 ^
--lua-desync=multisplit:pos=1:seqovl=480:seqovl_pattern=stun2 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--import=i ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=11 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--hostlist-exclude-domains=fonts.googleapis.com ^
--import=i ^
--payload=tls_client_hello,http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=4 ^
--lua-desync=multisplit:pos=1:seqovl=480:seqovl_pattern=stun2 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=8 ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum ^
--payload=unknown ^
--lua-desync=fake:blob=zero256:tcp_ts=-600000:repeats=8:payload=all ^
--lua-desync=multisplit:pos=1:seqovl=661:seqovl_pattern=tls_sferum:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=all ^
--lua-desync=fake:blob=quic_4pda:repeats=5:payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=5:payload=all
exit /b 0


:: STRATEGY 16 ==========================
:strat_body_16
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--blob=zero4:0x00000000 ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google2:repeats=3:ip_id=zero ^
--lua-desync=fake:blob=quic_google3:repeats=2:ip_id=zero ^
--lua-desync=send:repeats=1:dir=out:ip_id=zero ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--lua-desync=fakedsplit:pos=1,sld+2,midsld-1:nofake4:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:ip_id=zero:repeats=5 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:ip_id=zero:repeats=8 ^
--lua-desync=fakedsplit:pos=1,sld+2,midsld-1:nofake4:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:ip_id=zero:repeats=6 ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--lua-desync=fakedsplit:pos=1,sld+2,midsld-1:nofake4:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--lua-desync=fakedsplit:pos=1,sld+2,midsld-1:nofake4:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=11 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--lua-desync=fakedsplit:pos=1,sld+2,midsld-1:nofake4:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--lua-desync=fakedsplit:pos=1,sld+2,midsld-1:nofake4:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--lua-desync=fakedsplit:pos=1,sld+2,midsld-1:nofake4:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--lua-desync=fakedsplit:pos=1,sld+2,midsld-1:nofake4:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8 ^
--payload=unknown ^
--lua-desync=fake:blob=tls_sferum:tls_mod=rnd,sni=www.google.com:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8:payload=all ^
--lua-desync=fakedsplit:pos=1,sld+2,midsld-1:nofake4:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=8:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 17 ==========================
:strat_body_17
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=11 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=10000000:tcp_ack=-66000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=10000000:tcp_ack=-66000:ip_id=zero:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=10000000:tcp_ack=-66000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=10000000:tcp_ack=-66000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=11 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=10000000:tcp_ack=-66000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=10000000:tcp_ack=-66000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=10000000:tcp_ack=-66000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=10000000:tcp_ack=-66000:repeats=8 ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--payload=unknown ^
--lua-desync=fake:blob=tls_sferum:tls_mod=rnd,sni=www.google.com:tcp_seq=10000000:tcp_ack=-66000:repeats=8:payload=all ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 18 ==========================
:strat_body_18
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--blob=zero4:0x0F ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--lua-init=@"%LUA%quic-upgrade.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_rutube:repeats=5 ^
--lua-desync=quic_upgrade ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_ts=-600000:ip_id=zero:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1,midsld-1,endhost-1:seqovl=717:seqovl_pattern=tls_google2 ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_ts=-600000:ip_id=zero:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_ts=-600000:ip_id=zero:repeats=7 ^
--lua-desync=multisplit:pos=1,midsld-1,endhost-1:seqovl=717:seqovl_pattern=tls_google2:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_ts=-600000:ip_id=zero:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1,midsld-1,endhost-1:seqovl=717:seqovl_pattern=tls_google2 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1,midsld-1,endhost-1:seqovl=717:seqovl_pattern=tls_google2 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=11 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_ts=-600000:ip_id=zero:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1,midsld-1,endhost-1:seqovl=717:seqovl_pattern=tls_google2 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1,midsld-1,endhost-1:seqovl=717:seqovl_pattern=tls_google2 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_ts=-600000:ip_id=zero:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1,midsld-1,endhost-1:seqovl=717:seqovl_pattern=tls_google2 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=8 ^
--lua-desync=multisplit:pos=1,midsld-1,endhost-1:seqovl=717:seqovl_pattern=tls_google2 ^
--payload=unknown ^
--lua-desync=fake:blob=zero4:tcp_ts=-600000:ip_id=zero:repeats=11 ^
--lua-desync=fake:blob=tls_sferum:tls_mod=rnd,sni=www.google.com:tcp_ts=-600000:repeats=8:payload=all ^
--lua-desync=multisplit:pos=1,midsld-1,endhost-1:seqovl=717:seqovl_pattern=tls_google2:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 19 ==========================
:strat_body_19
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--blob=zero4:0x00000000 ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--lua-init=@"%LUA%quic-upgrade.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_rutube:repeats=5 ^
--lua-desync=quic_upgrade ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--lua-desync=fake:blob=quic_google2:repeats=3 ^
--lua-desync=fake:blob=quic_google3 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=6 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=5 ^
--lua-desync=multisplit:pos=sld,sld+3,endhost-1:seqovl=600:seqovl_pattern=tls_google3:ip_id=zero ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=6 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=5 ^
--lua-desync=multisplit:pos=sld,sld+3,endhost-1:seqovl=600:seqovl_pattern=tls_google3:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=11 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--payload=unknown ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:repeats=11:payload=all ^
--lua-desync=fake:blob=tls_sferum:tls_mod=rnd,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:repeats=11:payload=all ^
--lua-desync=multidisorder:pos=1,midsld:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 20 ==========================
:strat_body_20
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--blob=zero4:0x00000000 ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google2:repeats=2 ^
--lua-desync=fake:blob=quic_google3:repeats=1 ^
--lua-desync=udplen:increment=32:pattern=zero4:min=1200:max=1300 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--lua-desync=fake:blob=quic_google2:repeats=3 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:ip_id=zero:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=11 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=fake:blob=fake_default_tls:tls_mod=rnd,dupsid,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=-10000:tcp_ack=-66000:repeats=11 ^
--lua-desync=multidisorder:pos=1,midsld ^
--payload=unknown ^
--lua-desync=fake:blob=zero4:tcp_seq=-10000:tcp_ack=-66000:repeats=11:payload=all ^
--lua-desync=fake:blob=tls_sferum:tls_mod=rnd,sni=www.google.com:tcp_seq=-10000:tcp_ack=-66000:repeats=11:payload=all ^
--lua-desync=multidisorder:pos=1,midsld:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 21 ==========================
:strat_body_21
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:ip_id=zero:repeats=6 ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=fake:blob=tls_google:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=fake:blob=tls_google:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--lua-desync=fake:blob=tls_google:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6 ^
--payload=unknown ^
--lua-desync=fake:blob=stun2:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6:payload=all ^
--lua-desync=fake:blob=tls_google:tcp_seq=2:tcp_ack=-66000:tcp_ts_up:repeats=6:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=10:payload=all
exit /b 0


:: STRATEGY 22 ==========================
:strat_body_22
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:repeats=6 ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:ip_id=zero:repeats=6 ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=6 ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=6 ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n5 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=6 ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--payload=unknown ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=6:payload=all ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=12:payload=all
exit /b 0


:: STRATEGY 23 ==========================
:strat_body_23
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:repeats=6 ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=hostfakesplit:host=www.google.com:tcp_ts=-600000:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n4 ^
--payload=tls_client_hello ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:repeats=6 ^
--payload=http_req ^
--lua-desync=fake:blob=tls_sferum:tcp_ts=-600000:repeats=6 ^
--payload=unknown ^
--lua-desync=fake:blob=stun2:tcp_ts=-600000:repeats=6:payload=all ^
--lua-desync=fake:blob=tls_google:tcp_ts=-600000:repeats=6:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=12:payload=all
exit /b 0


:: STRATEGY 24 ==========================
:strat_body_24
start "zapret: %SNAME%" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,2053,2083,2087,2096,8443,%GameFilterTCP% --wf-udp-out=443,19294-19344,50000-50100,%GameFilterUDP% %YoutubeWSOptions% ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%zapret-lib.lua" ^
--lua-init=@"%LUA%zapret-antidpi.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" --ipset-exclude="%LISTS%ipset-exclude-user.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" --hostlist-exclude="%LISTS%list-exclude-user.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="Discord Voice" ^
--filter-udp=19294-19344,50000-50100 ^
--filter-l7=discord,stun ^
--payload=discord_ip_discovery,stun ^
--lua-desync=fake:blob=ACTIVE_DISCORD:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt"         --hostlist="%LISTS%list-general-user.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=multisplit:pos=1:seqovl=568:seqovl_pattern=tls_4pda ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="IP TLS" ^
--filter-tcp=80,443,8443 ^
--ipset="%LISTS%ipset-all.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=multisplit:pos=1:seqovl=568:seqovl_pattern=tls_4pda ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n3 ^
--payload=all ^
--lua-desync=multisplit:pos=1:seqovl=568:seqovl_pattern=tls_4pda:payload=all ^
--new ^
--name="GameFilter UDP" ^
--filter-udp=%GameFilterUDP% ^
--ipset="%LISTS%ipset-all.txt" ^
--import=i ^
--out-range=-n2 ^
--payload=all ^
--lua-desync=fake:blob=ACTIVE_GAME:repeats=12:payload=all
exit /b 0
