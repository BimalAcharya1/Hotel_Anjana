@echo off
setlocal EnableDelayedExpansion
title Anjana Hotel - Windows Setup (PostgreSQL 19)

cd /d "%~dp0"

echo.
echo ============================================================
echo   Anjana Hotel - Windows Setup (PostgreSQL 19)
echo ============================================================
echo.

REM ---- 1. Node.js -------------------------------------------------------
echo [1/9] Checking Node.js...
where node >nul 2>nul
if errorlevel 1 (
    echo   [X] Node.js not found. Install from https://nodejs.org/
    goto :fail
)
for /f "delims=" %%v in ('node -v') do echo   [OK] Node %%v

REM ---- 2. npm -----------------------------------------------------------
echo [2/9] Checking npm...
where npm >nul 2>nul
if errorlevel 1 (
    echo   [X] npm not found.
    goto :fail
)
for /f "delims=" %%v in ('npm -v') do echo   [OK] npm %%v

REM ---- 3. psql ----------------------------------------------------------
echo [3/9] Locating psql...
set "PSQL="
for /f "delims=" %%p in ('where psql 2^>nul') do (
    set "PSQL=%%p"
    echo   [OK] Found psql on PATH: "%%p"
    goto :psql_found
)
echo   psql not on PATH. Searching Program Files...
for %%V in (19 18 17 16 15 14 13 12) do (
    set "CANDIDATE=C:\Program Files\PostgreSQL\%%V\bin\psql.exe"
    echo     checking: !CANDIDATE!
    if exist "!CANDIDATE!" (
        set "PSQL=!CANDIDATE!"
        set "PATH=C:\Program Files\PostgreSQL\%%V\bin;!PATH!"
        echo   [OK] Found PostgreSQL %%V at C:\Program Files\PostgreSQL\%%V\bin
        goto :psql_found
    )
)
echo   [!] psql.exe was not found automatically.
echo   Please enter the FULL path to your PostgreSQL 19 "bin" folder.
echo   Default: C:\Program Files\PostgreSQL\19\bin
set "DEFAULT_PGBIN=C:\Program Files\PostgreSQL\19\bin"
set /p "USER_PGBIN=  PostgreSQL bin path [press Enter for default]: "
if "%USER_PGBIN%"=="" set "USER_PGBIN=%DEFAULT_PGBIN%"
if "%USER_PGBIN:~-1%"=="\" set "USER_PGBIN=%USER_PGBIN:~0,-1%"
if not exist "%USER_PGBIN%\psql.exe" (
    echo   [X] psql.exe not found in: "%USER_PGBIN%"
    goto :fail
)
set "PSQL=%USER_PGBIN%\psql.exe"
set "PATH=%USER_PGBIN%;%PATH%"
echo   [OK] Using psql: "%PSQL%"

:psql_found
echo.
echo   psql version:
for /f "delims=" %%v in ('"%PSQL%" --version') do echo     %%v

REM ---- 4. DB credentials ------------------------------------------------
echo.
echo [4/9] Database configuration
set "PGUSER=postgres"
set /p "PGPASS_RAW=  Enter your PostgreSQL password for user 'postgres': "
if "%PGPASS_RAW%"=="" (
    echo   [X] Password cannot be empty.
    goto :fail
)
REM URL-encode '@' in the password so pg driver doesn't misparse it
set "PGPASS=%PGPASS_RAW:@=%%40%"
set "DBNAME=anjana_hotel"
set "PGPASSWORD=%PGPASS_RAW%"
set "PGHOST=localhost"
set "PGPORT=5432"

REM ---- 5. Generate JWT secret ------------------------------------------
echo.
echo [5/9] Generating JWT secret...
for /f "delims=" %%s in ('node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"') do set "JWT_SECRET=%%s"
if "%JWT_SECRET%"=="" (
    echo   [X] Could not generate secret.
    goto :fail
)
echo   [OK] Secret generated

REM ---- 6. Create the database -------------------------------------------
echo.
echo [6/9] Creating database "%DBNAME%" (if missing)...
"%PSQL%" -U %PGUSER% -h %PGHOST% -p %PGPORT% -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='%DBNAME%'" > "%TEMP%\db_exists.txt" 2> "%TEMP%\db_err.txt"
set /p DB_EXISTS=<"%TEMP%\db_exists.txt"
if "%DB_EXISTS%"=="1" (
    echo   [OK] Database "%DBNAME%" already exists - skipping creation.
) else (
    "%PSQL%" -U %PGUSER% -h %PGHOST% -p %PGPORT% -d postgres -c "CREATE DATABASE %DBNAME%;"
    if errorlevel 1 (
        echo   [X] Failed to create database "%DBNAME%".
        type "%TEMP%\db_err.txt"
        del "%TEMP%\db_exists.txt" "%TEMP%\db_err.txt" >nul 2>nul
        goto :fail
    )
    echo   [OK] Database created
)
del "%TEMP%\db_exists.txt" "%TEMP%\db_err.txt" >nul 2>nul

REM ---- 7. Apply the idempotent schema/migrations every time ----------------
echo.
echo [7/9] Applying database schema and safe upgrades...
if not exist "database\hotel.sql" (
    echo   [X] database\hotel.sql not found.
    goto :fail
)
"%PSQL%" -U %PGUSER% -h %PGHOST% -p %PGPORT% -d %DBNAME% -v ON_ERROR_STOP=1 -f "database\hotel.sql"
if errorlevel 1 (
    echo   [X] Database schema update failed.
    goto :fail
)
"%PSQL%" -U %PGUSER% -h %PGHOST% -p %PGPORT% -d %DBNAME% -tAc "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='public' AND table_name IN ('users','rooms','bookings','menu_items','service_orders','staff_tasks','audit_logs','hotel_settings','hotel_media','hotel_reviews');" > "%TEMP%\tables.txt" 2>nul
set /p TABLE_COUNT=<"%TEMP%\tables.txt"
del "%TEMP%\tables.txt" >nul 2>nul
if not defined TABLE_COUNT set "TABLE_COUNT=0"
if %TABLE_COUNT% LSS 10 (
    echo   [X] Schema update appears incomplete - only %TABLE_COUNT% of 10 required tables exist.
    goto :fail
)
echo   [OK] Database schema and website tables are ready.

REM ---- 8. Backend .env + npm install -----------------------------------
echo.
echo [8/9] Configuring backend and installing dependencies...
if not exist "server" (
    echo   [X] server\ folder not found.
    goto :fail
)
pushd server

if not exist ".env" (
    > ".env" (
        echo PORT=5000
        echo DATABASE_URL=postgresql://%PGUSER%:%PGPASS%@localhost:%PGPORT%/%DBNAME%
        echo CLIENT_URL=http://localhost:5173
        echo JWT_ACCESS_SECRET=%JWT_SECRET%
        echo ACCESS_TOKEN_TTL=15m
        echo REFRESH_TOKEN_DAYS=7
        echo NODE_ENV=development
        echo TRUST_PROXY=false
    )
    echo   [OK] server\.env created
) else (
    echo   [!] server\.env already exists - leaving it untouched.
)

if exist "node_modules" (
    echo   [OK] Server dependencies already installed - skipping npm install.
) else (
    echo   Installing server dependencies...
    call npm install
    if errorlevel 1 (
        popd
        echo   [X] npm install failed in server\
        goto :fail
    )
    echo   [OK] Server dependencies installed
)
popd

if exist "client" (
    pushd client
    if not exist ".env" (
        echo VITE_API_URL=http://localhost:5000/api> ".env"
        echo   [OK] client\.env created
    )
    if exist "node_modules" (
        echo   [OK] Client dependencies already installed - skipping npm install.
    ) else (
        echo   Installing client dependencies...
        call npm install
        if errorlevel 1 (
            popd
            echo   [X] npm install failed in client\
            goto :fail
        )
        echo   [OK] Client dependencies installed
    )
    popd
) else (
    echo   [!] client\ folder not found - skipping frontend install.
)

REM ---- 9. Seed the Owner account ----------------------------------------
echo.
echo [9/9] Creating default Owner account (no prompts)...

pushd server

if not exist "src\scripts" mkdir "src\scripts"

REM Always rewrite seed-admin.js so the is_active fix is guaranteed present
echo   Writing src\scripts\seed-admin.js ...
> "src\scripts\seed-admin.js" (
    echo import { pool } from '../db.js';
    echo import { hashPassword } from '../services/security.js';
    echo.
    echo const EMAIL    = 'owner@anjanahotel.local';
    echo const NAME     = 'Hotel Owner';
    echo const PASSWORD = 'HotelAdmin2024!';
    echo.
    echo async function main^(^) {
    echo   const hash = await hashPassword^(PASSWORD^);
    echo   const { rows: [existing] } = await pool.query^(
    echo     'SELECT id FROM users WHERE LOWER^(email^)=LOWER^($1^)',
    echo     [EMAIL]
    echo   ^);
    echo.
    echo   let id;
    echo   if ^(existing^) {
    echo     await pool.query^(
    echo       `UPDATE users
    echo          SET role='owner',
    echo              full_name=$1,
    echo              must_change_password=TRUE,
    echo              is_active=TRUE,
    echo              failed_login_count=0,
    echo              locked_until=NULL
    echo        WHERE id=$2`,
    echo       [NAME, existing.id]
    echo     ^);
    echo     id = existing.id;
    echo     console.log^(`Updated existing account $^{EMAIL} -^> Owner and activated; existing password preserved.`^);
    echo   } else {
    echo     const { rows: [u] } = await pool.query^(
    echo       `INSERT INTO users^(email, full_name, role, password_hash, must_change_password, is_active^)
    echo        VALUES^($1,$2,'owner',$3,TRUE,TRUE^) RETURNING id`,
    echo       [EMAIL, NAME, hash]
    echo     ^);
    echo     id = u.id;
    echo     console.log^(`Created Owner account $^{EMAIL}.`^);
    echo   }
    echo.
    echo   await pool.query^(
    echo     `INSERT INTO audit_logs^(actor_id, actor_name, action, entity, entity_id, details^)
    echo      VALUES^(NULL,'CLI','user.seeded','user',$1,$2^)`,
    echo     [id, JSON.stringify^({ email: EMAIL, role: 'owner', source: 'seed-admin' }^)]
    echo   ^);
    echo.
    echo   console.log^('\n============================================================'^);
    echo   console.log^('  LOGIN CREDENTIALS'^);
    echo   console.log^('============================================================'^);
    echo   console.log^(`  Email    : $^{EMAIL}`^);
    echo   console.log^(`  Password : $^{PASSWORD}`^);
    echo   console.log^('============================================================\n'^);
    echo }
    echo.
    echo main^(^)
    echo   .catch^(err =^> { console.error^(`Error: $^{err.message}`^); process.exitCode = 1; }^)
    echo   .finally^(^(^) =^> pool.end^(^)^);
)
echo   [OK] src\scripts\seed-admin.js written

call node src\scripts\seed-admin.js
if errorlevel 1 (
    popd
    echo   [X] Failed to seed Owner account. See the error above.
    goto :fail
)
popd

echo.
echo ============================================================
echo   Setup complete.
echo ============================================================
echo.
echo   LOGIN CREDENTIALS
echo   ----------------------------------------------------------
echo     Email    : owner@anjanahotel.local
echo     Password : HotelAdmin2024!  (change required at first sign-in)
echo   ----------------------------------------------------------
echo.
echo Next steps - open TWO terminals in VS Code:
echo.
echo   Terminal 1:
echo       cd server
echo       npm run dev
echo.
echo   Terminal 2:
echo       cd client
echo       npm run dev
echo.
echo Open http://localhost:5173 to visit the public hotel website. Use Staff Login to access the operations dashboard.
echo.
pause
endlocal
exit /b 0

:fail
echo.
echo *** Setup stopped. Fix the issue above and re-run setup.bat ***
echo.
pause
endlocal
exit /b 1