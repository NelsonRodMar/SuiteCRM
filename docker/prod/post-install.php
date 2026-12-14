<?php
/**
 * Adjusts config.php after the silent install, for a read-only code folder:
 * logs go to the state volume, the bundled language packs are enabled and
 * cron.php may run as www-data.
 */
if (PHP_SAPI !== 'cli') {
    exit(1);
}

define('sugarEntry', true);
chdir('/var/www/html');

require 'config.php';
require_once 'include/utils/file_utils.php';
require_once 'include/utils/array_utils.php';

$sugar_config['log_dir'] = '/var/www/state/logs';
$sugar_config['cron']['allowed_cron_users'] = ['www-data'];

// Enable every language pack baked into the image
$names = ['fr_FR' => 'Français'];
foreach (glob('include/language/*.lang.php') as $file) {
    $code = basename($file, '.lang.php');
    if (!isset($sugar_config['languages'][$code])) {
        $sugar_config['languages'][$code] = $names[$code] ?? $code;
    }
}
ksort($sugar_config['languages']);

if (!write_array_to_file('sugar_config', $sugar_config, 'config.php')) {
    fwrite(STDERR, "Could not write config.php\n");
    exit(1);
}
echo 'Languages enabled: ' . implode(', ', array_keys($sugar_config['languages'])) . "\n";
