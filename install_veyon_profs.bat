@echo off
setlocal EnableExtensions EnableDelayedExpansion
rem ==========================================================
rem  INSTALLATION D'UN POSTE PROF - double-clic suffit.
rem  - Premiere installation de l'etablissement (aucune cle privee sur la
rem    cle USB) : installe Veyon, CREE la paire de cles "profs" et la copie
rem    sur la cle USB (config\cles_eleves et config\cles_profs).
rem  - Postes profs suivants : reutilise les cles de la cle USB, donc les
rem    memes cles partout.
rem ==========================================================
rem Se placer dans le dossier du script
cd /d "%~dp0"

rem --- Droits administrateur : demandes automatiquement (double-clic) ---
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
>>"%LOG%" echo ===== Installation prof - %DATE% %TIME% - %ComputerName% =====

set "DETAIL="
set "AVERT="
set "CREEE="
set "INSTALLE=0"

rem ==========================================================
rem  1. FICHIERS DE BASE
rem ==========================================================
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

rem ==========================================================
rem  2. CLE PRIVEE SUR LA CLE USB ?  Sinon : premiere installation
rem ==========================================================
set "PRIV_USB=0"
for /d %%k in ("config\cles_profs\keys\private\*") do (
    if exist "%%k\key" set /a PRIV_USB+=1
)
if %PRIV_USB% GTR 0 goto :validation

set "ETAPE=Premiere installation : creation des cles"
echo.
echo  Aucune cle privee sur la cle USB : premiere installation.
echo  Une paire de cles "profs" va etre creee, puis copiee sur la cle USB.
echo.

rem Des cles publiques existent deja sans cle privee : on demande confirmation
set "PUB_EXISTE="
for /d %%k in ("config\cles_eleves\keys\public\*" "config\cles_profs\keys\public\*") do (
    if exist "%%k\key" set "PUB_EXISTE=1"
)
if defined PUB_EXISTE (
    echo  ATTENTION : la cle USB contient deja des cles publiques, mais aucune cle privee.
    echo  Creer une NOUVELLE paire les remplace. Les postes eleves deja installes
    echo  devront alors recevoir la nouvelle cle avec maj_cles_eleves.bat.
    echo  Si vous avez la cle privee d'origine, remettez-la dans
    echo  config\cles_profs\keys\private\NOM\key et relancez plutot ce script.
    echo.
    choice /c ON /m "Creer une nouvelle paire de cles (O = oui, N = non)"
    if errorlevel 2 (
        set "ETAPE=Creation des cles annulee"
        set "DETAIL=Aucune modification faite. Remettez la cle privee sur la cle USB ou relancez et choisissez O."
        goto :echec
    )
)

call :installer_veyon
if errorlevel 1 goto :echec

set "ETAPE=Creation de la paire de cles"
if exist "%ProgramData%\Veyon\keys\private\profs\key" (
    echo Une paire "profs" existe deja sur ce poste : elle est reutilisee.
    >>"%LOG%" echo Paire profs existante reutilisee sur ce poste
) else (
    echo Creation de la paire de cles "profs", patientez...
    "%ProgramFiles%\Veyon\veyon-cli.exe" authkeys create profs >>"%LOG%" 2>&1
    if errorlevel 1 (
        set "DETAIL=veyon-cli authkeys create profs a echoue."
        goto :echec
    )
)
if not exist "%ProgramData%\Veyon\keys\private\profs\key" (
    set "DETAIL=Cle privee introuvable apres creation : %ProgramData%\Veyon\keys\private\profs\key"
    goto :echec
)
if not exist "%ProgramData%\Veyon\keys\public\profs\key" (
    set "DETAIL=Cle publique introuvable apres creation : %ProgramData%\Veyon\keys\public\profs\key"
    goto :echec
)

set "ETAPE=Copie des cles sur la cle USB"
echo %ETAPE%...
set "DETAIL=Impossible d'ecrire sur la cle USB : est-elle protegee en ecriture ?"
if not exist "config\cles_eleves\keys\public\profs" mkdir "config\cles_eleves\keys\public\profs"
if not exist "config\cles_profs\keys\public\profs" mkdir "config\cles_profs\keys\public\profs"
if not exist "config\cles_profs\keys\private\profs" mkdir "config\cles_profs\keys\private\profs"
copy /y "%ProgramData%\Veyon\keys\public\profs\key" "config\cles_eleves\keys\public\profs\key" >>"%LOG%" 2>&1
if errorlevel 1 goto :echec
copy /y "%ProgramData%\Veyon\keys\public\profs\key" "config\cles_profs\keys\public\profs\key" >>"%LOG%" 2>&1
if errorlevel 1 goto :echec
copy /y "%ProgramData%\Veyon\keys\private\profs\key" "config\cles_profs\keys\private\profs\key" >>"%LOG%" 2>&1
if errorlevel 1 goto :echec
set "DETAIL="

rem Retire de la cle USB les anciennes cles publiques (kit d'origine, ancienne paire) :
rem elles seraient sinon installees sur les postes eleves
for /d %%k in ("config\cles_eleves\keys\public\*" "config\cles_profs\keys\public\*") do (
    if /i not "%%~nxk"=="profs" (
        rd /s /q "%%k"
        >>"%LOG%" echo Ancienne cle publique retiree de la cle USB : %%k
        echo   Ancienne cle publique retiree de la cle USB : %%k
    )
)
set "CREEE=1"
>>"%LOG%" echo Paire de cles profs creee et copiee sur la cle USB

rem ==========================================================
rem  3. CONTROLE DES CLES DE LA CLE USB
rem ==========================================================
:validation
set "ETAPE=Controle des cles de la cle USB"
echo %ETAPE%...
if not exist config\cles_profs\keys\private (
    set "DETAIL=Dossier absent : config\cles_profs\keys\private"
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

rem ==========================================================
rem  4. INSTALLATION SUR CE POSTE
rem ==========================================================
if %INSTALLE%==0 (
    call :installer_veyon
    if errorlevel 1 goto :echec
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
if defined CREEE (
    echo.
    echo  PREMIERE INSTALLATION : la paire de cles a ete creee et copiee
    echo  sur la cle USB. Rangez cette cle USB en lieu sur : elle contient
    echo  la cle privee. Pour les autres postes profs, utilisez cette meme cle.
    echo  Postes eleves : lancez install_veyon_eleves.bat sur chacun.
)
if defined AVERT echo  Avec avertissement : voir les lignes ATTENTION ci-dessus
echo.
echo  Dernier test : Veyon Configurator, Authentification, Tester
echo ############################################
pause
exit /b 0


rem ==========================================================
rem  Copie la configuration et installe Veyon avec la console Master
rem  Positionne ETAPE / DETAIL et errorlevel 1 en cas d'echec
rem ==========================================================
:installer_veyon
set "ETAPE=Copie de la configuration"
echo %ETAPE%...
xcopy config\config.json "%ProgramData%\Veyon\" /R /H /Y >>"%LOG%" 2>&1
if errorlevel 1 exit /b 1
set "ETAPE=Installation de Veyon"
echo %ETAPE%, patientez...
start "" /wait veyon-setup.exe /S /ApplyConfig="%ProgramData%\Veyon\config.json"
if errorlevel 1 exit /b 1
if not exist "%ProgramFiles%\Veyon\veyon-master.exe" (
    set "DETAIL=Veyon Master n'est pas installe : %ProgramFiles%\Veyon\veyon-master.exe est introuvable."
    exit /b 1
)
set "INSTALLE=1"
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
rem  %1 = nom de la paire de cles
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
