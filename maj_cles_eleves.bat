@echo off
setlocal EnableExtensions EnableDelayedExpansion
rem ==========================================================
rem  MISE A JOUR DES CLES sur un poste ELEVE deja installe.
rem  Ne reinstalle pas Veyon, ne touche ni au nom du poste ni a
rem  postes.csv : copie seulement la cle publique de config\cles_eleves,
rem  supprime les anciennes cles publiques, redemarre le service.
rem ==========================================================
rem Se placer dans le dossier du script (indispensable si lance "en tant qu'administrateur")
cd /d "%~dp0"

rem --- Verification des droits administrateur ---
net session >nul 2>&1
if errorlevel 1 (
    if /i "%~1"=="/admin" (
        color 4F
        echo.
        echo  Les droits administrateur ont ete refuses : impossible de continuer.
        echo  Relancez le script et acceptez la fenetre Windows.
        echo.
        pause
        exit /b 1
    )
    echo Demande des droits administrateur : validez la fenetre Windows...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -ArgumentList '/admin' -Verb RunAs"
    if errorlevel 1 (
        color 4F
        echo.
        echo  Impossible d'obtenir les droits administrateur.
        echo  Clic droit sur le fichier, puis "Executer en tant qu'administrateur".
        echo.
        pause
    )
    exit /b 0
)

rem --- Journal : un fichier par poste dans le dossier logs ---
if not exist logs mkdir logs
set "LOG=%~dp0logs\%ComputerName%.log"
>>"%LOG%" echo.
>>"%LOG%" echo ===== Mise a jour des cles eleve - %DATE% %TIME% - %ComputerName% =====

set "DETAIL="
set "ETAPE=Controle des fichiers de la cle USB"
echo %ETAPE%...
if not exist config\cles_eleves\keys\public (
    set "DETAIL=Dossier absent : config\cles_eleves\keys\public"
    goto :echec
)
rem Securite : aucune cle privee ne doit etre dans le dossier eleves
if exist config\cles_eleves\keys\private (
    set "DETAIL=Un dossier PRIVE est present dans config\cles_eleves. Supprimez config\cles_eleves\keys\private"
    goto :echec
)
findstr /s /m /c:"PRIVATE KEY" "config\cles_eleves\*" >nul 2>&1
if not errorlevel 1 (
    set "DETAIL=Une CLE PRIVEE se trouve dans config\cles_eleves. Retirez-la : seule la cle publique va sur les postes eleves."
    goto :echec
)
set "NB_CLES=0"
set "CLE_NOM="
for /d %%k in ("config\cles_eleves\keys\public\*") do (
    if exist "%%k\key" (
        call :verif_publique "%%k\key"
        if errorlevel 1 goto :echec
        set /a NB_CLES+=1
        set "CLE_NOM=%%~nxk"
    )
)
if %NB_CLES%==0 (
    set "DETAIL=Cle publique absente. Attendu : config\cles_eleves\keys\public\NOM\key  (fichier nomme key, sans extension)"
    goto :echec
)

set "ETAPE=Controle de ce poste"
echo %ETAPE%...
if not exist "%ProgramFiles%\Veyon\veyon-cli.exe" (
    set "DETAIL=Veyon n'est pas installe sur ce poste. Lancez install_veyon_eleves.bat a la place."
    goto :echec
)
rem Securite : un poste eleve ne doit jamais contenir de cle privee
for /d %%k in ("%ProgramData%\Veyon\keys\private\*") do (
    if exist "%%k\key" (
        set "DETAIL=Une CLE PRIVEE est presente sur ce poste eleve : %%k   Supprimez-la, puis relancez."
        goto :echec
    )
)

set "ETAPE=Copie des cles"
echo %ETAPE%...
xcopy config\cles_eleves "%ProgramData%\Veyon\" /S /E /R /H /Y >>"%LOG%" 2>&1
if errorlevel 1 goto :echec

set "ETAPE=Suppression des anciennes cles publiques"
echo %ETAPE%...
for /d %%k in ("%ProgramData%\Veyon\keys\public\*") do (
    if not exist "config\cles_eleves\keys\public\%%~nxk\key" (
        rd /s /q "%%k"
        >>"%LOG%" echo Ancienne cle publique supprimee : %%~nxk
        echo   Ancienne cle supprimee : %%~nxk
    )
)

set "ETAPE=Verification des cles installees"
echo %ETAPE%...
for /d %%k in ("config\cles_eleves\keys\public\*") do (
    if exist "%%k\key" (
        if not exist "%ProgramData%\Veyon\keys\public\%%~nxk\key" (
            set "DETAIL=Cle non copiee : %ProgramData%\Veyon\keys\public\%%~nxk\key"
            goto :echec
        )
        fc /b "%%k\key" "%ProgramData%\Veyon\keys\public\%%~nxk\key" >nul 2>&1
        if errorlevel 1 (
            set "DETAIL=La cle installee est differente de celle de la cle USB : %%~nxk"
            goto :echec
        )
    )
)
"%ProgramFiles%\Veyon\veyon-cli.exe" authkeys list >>"%LOG%" 2>&1

set "ETAPE=Redemarrage du service Veyon"
echo %ETAPE%...
net stop VeyonService >>"%LOG%" 2>&1
net start VeyonService >>"%LOG%" 2>&1
if errorlevel 1 goto :echec

set "ETAPE=Verification du service Veyon"
echo %ETAPE%...
timeout /t 3 /nobreak >nul 2>&1
net start | find /i "Veyon" >nul
if errorlevel 1 (
    set "DETAIL=Le service VeyonService ne tourne pas."
    goto :echec
)
netstat -an | find ":11100" >nul
if errorlevel 1 (
    set "DETAIL=Veyon n'ecoute pas sur le port 11100 : pare-feu ou service en echec."
    goto :echec
)

>>"%LOG%" echo Mise a jour OK - cle : !CLE_NOM!
color 2F
echo.
echo ############################################
echo  CLES MISES A JOUR sur %ComputerName%
echo  Cle publique installee : !CLE_NOM!
echo ############################################
pause
exit /b 0


rem ==========================================================
rem  Verifie qu'un fichier est bien une cle PUBLIQUE Veyon
rem  %1 = fichier. En cas de probleme : DETAIL rempli, errorlevel 1
rem ==========================================================
:verif_publique
set "DETAIL="
if %~z1 EQU 0 (
    set "DETAIL=Fichier de cle vide : %~1"
    exit /b 1
)
findstr /c:"PRIVATE KEY" "%~1" >nul
if not errorlevel 1 (
    set "DETAIL=CLE PRIVEE trouvee a la place d'une cle publique : %~1"
    exit /b 1
)
findstr /c:"BEGIN PUBLIC KEY" "%~1" >nul
if errorlevel 1 (
    set "DETAIL=Ce fichier n'est pas une cle publique Veyon : %~1"
    exit /b 1
)
exit /b 0


:echec
color 4F
>>"%LOG%" echo ECHEC : %ETAPE%
if defined DETAIL >>"%LOG%" echo !DETAIL!
echo.
echo ############################################
echo  ECHEC : %ETAPE%
if defined DETAIL echo  !DETAIL!
echo  Details dans le journal :
echo  %LOG%
echo ############################################
pause
exit /b 1
