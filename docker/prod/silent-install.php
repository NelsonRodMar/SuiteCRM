<?php
/**
 * Runs SuiteCRM's silent installer from the command line, with settings from
 * environment variables. Based on tests/testinstall.php.
 *
 * The installer only reads its settings from config_si.php, so that file is
 * written with mode 600 for the duration of the install and always deleted.
 */
if (PHP_SAPI !== 'cli') {
    exit(1);
}

$env = static function (string $name, ?string $default = null): string {
    $value = getenv($name);
    if ($value === false || $value === '') {
        if ($default === null) {
            fwrite(STDERR, "Missing environment variable $name\n");
            exit(1);
        }
        return $default;
    }
    return $value;
};

$siteUrl = rtrim($env('SUITECRM_SITE_URL'), '/');
$host = parse_url($siteUrl, PHP_URL_HOST) ?: 'localhost';

$sugar_config_si = [
    'setup_site_url' => $siteUrl,
    'setup_system_name' => $env('SUITECRM_SYSTEM_NAME', 'SuiteCRM'),
    'setup_site_admin_user_name' => $env('SUITECRM_ADMIN_USER'),
    'setup_site_admin_password' => $env('SUITECRM_ADMIN_PASSWORD'),
    'setup_site_admin_email' => $env('SUITECRM_ADMIN_EMAIL', ''),

    // The database and its user already exist (created by the db container)
    'setup_db_type' => 'mysql',
    'setup_db_host_name' => $env('DB_HOST'),
    'setup_db_port_num' => $env('DB_PORT', '3306'),
    'setup_db_database_name' => $env('DB_NAME'),
    'setup_db_admin_user_name' => $env('DB_USER'),
    'setup_db_admin_password' => $env('DB_PASSWORD'),
    'dbUSRData' => 'same',
    'setup_db_create_database' => 0,
    'setup_db_create_sugarsales_user' => false,
    'setup_db_drop_tables' => 0,
    'setup_db_username_is_privileged' => true,
    'setup_db_pop_demo_data' => false,

    'default_language' => $env('SUITECRM_DEFAULT_LANGUAGE', 'en_us'),
    'default_currency_iso4217' => $env('SUITECRM_CURRENCY_ISO', 'EUR'),
    'default_currency_name' => $env('SUITECRM_CURRENCY_NAME', 'Euro'),
    'default_currency_symbol' => $env('SUITECRM_CURRENCY_SYMBOL', '€'),
    'default_date_format' => $env('SUITECRM_DATE_FORMAT', 'd/m/Y'),
    'default_time_format' => $env('SUITECRM_TIME_FORMAT', 'H:i'),
    'default_decimal_seperator' => $env('SUITECRM_DECIMAL_SEPARATOR', ','),
    'default_number_grouping_seperator' => $env('SUITECRM_GROUPING_SEPARATOR', ' '),
    'default_locale_name_format' => 's f l',
    'default_export_charset' => 'UTF-8',
    'export_delimiter' => ',',
    'setup_site_sugarbeet_automatic_checks' => false,
];

$_SERVER['HTTP_HOST'] = $host;
$_SERVER['SERVER_NAME'] = $host;
$_SERVER['REQUEST_URI'] = 'install.php';
$_SERVER['SERVER_SOFTWARE'] = 'Apache';
$_SERVER['SERVER_PORT'] = parse_url($siteUrl, PHP_URL_SCHEME) === 'https' ? '443' : '80';
$_REQUEST['goto'] = 'SilentInstall';
$_REQUEST['cli'] = true;
// Avoids a warning in modules/Users/Save.php during installation
$_POST['email_reminder_checked'] = false;

chdir('/var/www/html');
$siFile = '/var/www/html/config_si.php';
$old = umask(077);
file_put_contents($siFile, "<?php\n\$sugar_config_si = " . var_export($sugar_config_si, true) . ";\n");
umask($old);
register_shutdown_function(static function () use ($siFile): void {
    @unlink($siFile);
});

try {
    ob_start();
    require_once 'install.php';
    ob_end_clean();
} catch (Throwable $e) {
    ob_end_clean();
    fwrite(STDERR, 'INSTALLATION FAILED: ' . $e->getMessage() . ' in ' . $e->getFile() . ':' . $e->getLine() . "\n");
    exit(1);
}
