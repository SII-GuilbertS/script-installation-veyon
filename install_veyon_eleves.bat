@echo off
setlocal EnableExtensions EnableDelayedExpansion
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
>>"%LOG%" echo ===== Installation eleve - %DATE% %TIME% - %ComputerName% =====

rem ==========================================================
rem  CONTROLES AVANT INSTALLATION
rem ==========================================================
set "DETAIL="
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
rem Au moins une cle publique valide, au bon emplacement : keys\public\NOM\key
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
rem Securite : un poste eleve ne doit jamais contenir de cle privee
for /d %%k in ("%ProgramData%\Veyon\keys\private\*") do (
    if exist "%%k\key" (
        set "DETAIL=Une CLE PRIVEE est deja presente sur ce poste eleve : %%k   Supprimez-la, puis relancez."
        goto :echec
    )
)
>>"%LOG%" echo Controles OK - cle publique : !CLE_NOM!

set "ETAPE=Copie de la configuration"
echo %ETAPE%...
xcopy config\config.json "%ProgramData%\Veyon\" /R /H /Y >>"%LOG%" 2>&1
if errorlevel 1 goto :echec

set "ETAPE=Installation de Veyon"
echo %ETAPE%, patientez...
start "" /wait veyon-setup.exe /S /NoMaster /ApplyConfig="%ProgramData%\Veyon\config.json"
if errorlevel 1 goto :echec
if not exist "%ProgramFiles%\Veyon\veyon-cli.exe" (
    set "DETAIL=Veyon n'est pas installe : %ProgramFiles%\Veyon\veyon-cli.exe est introuvable."
    goto :echec
)

set "ETAPE=Copie des cles"
echo %ETAPE%...
xcopy config\cles_eleves "%ProgramData%\Veyon\" /S /E /R /H /Y >>"%LOG%" 2>&1
if errorlevel 1 goto :echec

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

>>"%LOG%" echo Installation OK
echo.
echo ############################################
echo Nom Windows de l'ordinateur : %ComputerName%
echo ############################################
echo.

rem --- Nom affiche dans Veyon (le nom Windows n'est PAS modifie) ---
rem Nomenclature : SALLE-PC01, SALLE-PC02, ...
rem Les postes sont enregistres dans postes.csv, a cote de ce script.
rem Ce fichier sera ensuite importe sur le poste prof avec importer_postes_veyon.bat
rem Format d'une ligne : nom Windows;salle;nom affiche
set "SALLE="
set "SALLE_PC="
set "DERNIERE="
set "NOM_AFFICHE="
set "LISTE=|"
set "MAX=0"

rem Lecture du CSV existant : salles deja connues, derniere salle utilisee,
rem et ce poste y est-il deja ? (un meme postes.csv peut contenir plusieurs salles)
if exist postes.csv (
    for /f "usebackq tokens=1-3 delims=;" %%a in ("postes.csv") do (
        set "DERNIERE=%%b"
        if "!LISTE:|%%b|=!"=="!LISTE!" set "LISTE=!LISTE!%%b|"
        if /i "%%a"=="%ComputerName%" (
            set "NOM_AFFICHE=%%c"
            set "SALLE_PC=%%b"
        )
    )
)

if defined NOM_AFFICHE (
    set "SALLE=!SALLE_PC!"
) else if defined DERNIERE (
    rem Des salles existent deja : on propose de rester dans la derniere ou d'en choisir une autre
    set "AFF=!LISTE:~1,-1!"
    set "AFF=!AFF:|= / !"
    echo Salles deja enregistrees dans postes.csv : !AFF!
    echo Entree = rester dans la salle !DERNIERE!. Sinon tapez une autre salle, nouvelle ou existante.
    echo Caracteres autorises : lettres sans accent, chiffres, espace, point, - et _
    call :demander SALLE "Salle de ce poste" "!DERNIERE!"
) else (
    echo Premier poste : indiquez la salle.
    echo Caracteres autorises : lettres sans accent, chiffres, espace, point, - et _
    call :demander SALLE "Salle, ex : S12"
)

if defined NOM_AFFICHE (
    rem Reinstallation : le poste garde son nom, rien n'est ajoute au CSV
    echo Ce poste est deja enregistre dans la salle !SALLE! : il garde son nom.
    echo Pour le deplacer dans une autre salle, supprimez sa ligne dans postes.csv puis relancez.
    >>"%LOG%" echo Reinstallation, nom conserve : !NOM_AFFICHE!
) else (
    rem Plus grand numero deja utilise dans cette salle
    if exist postes.csv (
        for /f "usebackq tokens=1-3 delims=;" %%a in ("postes.csv") do (
            if /i "%%b"=="!SALLE!" call :numero "%%c"
        )
    )
    set /a SUIVANT=MAX+1
    if !SUIVANT! lss 10 (set "NUM=0!SUIVANT!") else (set "NUM=!SUIVANT!")
    set "NOM_AFFICHE=!SALLE!-PC!NUM!"

    set "ETAPE=Enregistrement dans postes.csv"
    >>postes.csv echo %ComputerName%;!SALLE!;!NOM_AFFICHE!
    if errorlevel 1 goto :echec
    >>"%LOG%" echo Nom affiche : !NOM_AFFICHE! - Salle : !SALLE!
)

color 2F
echo.
echo ############################################
echo  INSTALLATION TERMINEE
echo  Cle publique installee : !CLE_NOM!
echo  %ComputerName% sera affiche "!NOM_AFFICHE!" dans "!SALLE!"
echo ############################################
pause
exit /b 0


rem ==========================================================
rem  Pose une question et refuse les caracteres non autorises
rem  %1 = variable a remplir, %2 = question
rem ==========================================================
:demander
set "SAISIE="
set "DEF=%~3"
if defined DEF (set /p "SAISIE=%~2 [!DEF!] : ") else (set /p "SAISIE=%~2 : ")
if not defined SAISIE set "SAISIE=!DEF!"
if not defined SAISIE goto :demander
>"%TEMP%\veyon_saisie.txt" echo(!SAISIE!
findstr /r /x /c:"[ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 ._-]*" "%TEMP%\veyon_saisie.txt" >nul
if errorlevel 1 (
    echo   Caracteres non autorises, recommencez.
    goto :demander
)
set "%~1=!SAISIE!"
exit /b 0


rem ==========================================================
rem  Lit le numero d'un nom du type SALLE-PC07 et met a jour MAX
rem  %1 = nom affiche
rem ==========================================================
:numero
set "N=%~1"
rem Garde ce qui suit "-PC" (si absent, le nom est ignore)
if "!N:*-PC=!"=="!N!" exit /b 0
set "N=!N:*-PC=!"
rem Retire les zeros de tete (sinon 08 et 09 sont mal compris)
:numero_zeros
if not "!N:~0,1!"=="0" goto :numero_suite
if "!N!"=="0" goto :numero_suite
set "N=!N:~1!"
goto :numero_zeros
:numero_suite
if not defined N exit /b 0
rem Ignore si ce n'est pas uniquement des chiffres
for /f "delims=0123456789" %%x in ("!N!") do exit /b 0
if !N! gtr !MAX! set "MAX=!N!"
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
