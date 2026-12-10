@echo off
setlocal EnableExtensions EnableDelayedExpansion
rem Se placer dans le dossier du script (indispensable si lance "en tant qu'administrateur")
cd /d "%~dp0"

rem --- Verification des droits administrateur ---
net session >nul 2>&1
if errorlevel 1 (
    color 4F
    echo.
    echo  Ce script doit etre lance EN TANT QU'ADMINISTRATEUR.
    echo  Clic droit sur le fichier, puis "Executer en tant qu'administrateur".
    echo.
    pause
    exit /b 1
)

rem --- Journal : un fichier par poste dans le dossier logs ---
if not exist logs mkdir logs
set "LOG=%~dp0logs\%ComputerName%.log"
>>"%LOG%" echo.
>>"%LOG%" echo ===== Installation prof - %DATE% %TIME% - %ComputerName% =====

rem ==========================================================
rem  CONTROLES AVANT INSTALLATION
rem ==========================================================
set "DETAIL="
set "AVERT="
set "ETAPE=Controle des fichiers de la cle USB"
echo %ETAPE%...
if not exist veyon-setup.exe (
    set "DETAIL=veyon-setup.exe est absent du dossier des scripts."
    goto :echec
)
if not exist config\config.json (
    set "DETAIL=config\config.json est absent."
    goto :echec
)
if not exist config\cles_profs\keys\private (
    set "DETAIL=Dossier absent : config\cles_profs\keys\private   La cle privee doit etre dans config\cles_profs\keys\private\NOM\key"
    goto :echec
)

rem Au moins une cle privee valide, avec sa cle publique de meme nom
rem dans cles_profs ET dans cles_eleves (identiques)
set "NB_PRIV=0"
set "CLE_NOM="
for /d %%k in ("config\cles_profs\keys\private\*") do (
    if exist "%%k\key" (
        call :verif_privee "%%k\key"
        if errorlevel 1 goto :echec
        call :verif_paire "%%~nxk"
        if errorlevel 1 goto :echec
        set /a NB_PRIV+=1
        set "CLE_NOM=%%~nxk"
    )
)
if %NB_PRIV%==0 (
    set "DETAIL=Cle privee absente. Attendu : config\cles_profs\keys\private\NOM\key  (fichier nomme key, sans extension)"
    goto :echec
)

rem Avertissement : cle publique dont le nom ne correspond a aucune cle privee
for /d %%k in ("config\cles_profs\keys\public\*" "config\cles_eleves\keys\public\*") do (
    if exist "%%k\key" (
        if not exist "config\cles_profs\keys\private\%%~nxk\key" (
            set "AVERT=1"
            echo  ATTENTION : cle publique "%%~nxk" sans cle privee du meme nom : %%k
            >>"%LOG%" echo ATTENTION : cle publique sans cle privee du meme nom : %%k
        )
    )
)
>>"%LOG%" echo Controles OK - cle : !CLE_NOM!

set "ETAPE=Copie de la configuration"
echo %ETAPE%...
xcopy config\config.json "%ProgramData%\Veyon\" /R /H /Y >>"%LOG%" 2>&1
if errorlevel 1 goto :echec

set "ETAPE=Installation de Veyon"
echo %ETAPE%, patientez...
start "" /wait veyon-setup.exe /S /ApplyConfig="%ProgramData%\Veyon\config.json"
if errorlevel 1 goto :echec
if not exist "%ProgramFiles%\Veyon\veyon-master.exe" (
    set "DETAIL=Veyon Master n'est pas installe : %ProgramFiles%\Veyon\veyon-master.exe est introuvable."
    goto :echec
)

set "ETAPE=Copie des cles"
echo %ETAPE%...
xcopy config\cles_profs "%ProgramData%\Veyon\" /S /E /R /H /Y >>"%LOG%" 2>&1
if errorlevel 1 goto :echec

set "ETAPE=Verification des cles installees"
echo %ETAPE%...
for /d %%k in ("config\cles_profs\keys\private\*") do (
    if exist "%%k\key" (
        if not exist "%ProgramData%\Veyon\keys\private\%%~nxk\key" (
            set "DETAIL=Cle privee non copiee : %ProgramData%\Veyon\keys\private\%%~nxk\key"
            goto :echec
        )
        fc /b "%%k\key" "%ProgramData%\Veyon\keys\private\%%~nxk\key" >nul 2>&1
        if errorlevel 1 (
            set "DETAIL=La cle privee installee est differente de celle de la cle USB : %%~nxk"
            goto :echec
        )
        if not exist "%ProgramData%\Veyon\keys\public\%%~nxk\key" (
            set "DETAIL=Cle publique non copiee : %ProgramData%\Veyon\keys\public\%%~nxk\key"
            goto :echec
        )
    )
)
rem Liste des cles vues par Veyon, pour le journal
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

>>"%LOG%" echo Installation OK
color 2F
echo.
echo ############################################
echo  INSTALLATION TERMINEE sur %ComputerName%
echo  Cle installee : !CLE_NOM!
if defined AVERT echo  Avec avertissement : voir les lignes ATTENTION ci-dessus
echo.
echo  Dernier test : Veyon Configurator, Authentification, Tester
echo ############################################
pause
exit /b 0


rem ==========================================================
rem  Verifie qu'un fichier est bien une cle PRIVEE Veyon
rem  %1 = fichier. En cas de probleme : DETAIL rempli, errorlevel 1
rem ==========================================================
:verif_privee
set "DETAIL="
if %~z1 EQU 0 (
    set "DETAIL=Fichier de cle vide : %~1"
    exit /b 1
)
findstr /c:"PRIVATE KEY" "%~1" >nul
if errorlevel 1 (
    set "DETAIL=Ce fichier n'est pas une cle privee Veyon : %~1"
    exit /b 1
)
exit /b 0


rem ==========================================================
rem  Verifie la cle publique associee a une cle privee
rem  %1 = nom de la paire de cles (ex : admin)
rem  Les cles publiques de cles_profs et cles_eleves doivent exister
rem  et etre identiques
rem ==========================================================
:verif_paire
if not exist "config\cles_profs\keys\public\%~1\key" (
    set "DETAIL=Cle publique absente : config\cles_profs\keys\public\%~1\key"
    exit /b 1
)
call :verif_publique "config\cles_profs\keys\public\%~1\key"
if errorlevel 1 exit /b 1
if not exist "config\cles_eleves\keys\public\%~1\key" (
    set "DETAIL=Cle publique absente : config\cles_eleves\keys\public\%~1\key"
    exit /b 1
)
call :verif_publique "config\cles_eleves\keys\public\%~1\key"
if errorlevel 1 exit /b 1
fc /b "config\cles_profs\keys\public\%~1\key" "config\cles_eleves\keys\public\%~1\key" >nul 2>&1
if errorlevel 1 (
    set "DETAIL=Les cles publiques de cles_profs et de cles_eleves sont differentes pour %~1"
    exit /b 1
)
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
