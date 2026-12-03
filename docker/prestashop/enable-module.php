<?php
/**
 * Enables a module in every shop (bin/setup.sh runs it inside the prestashop container, as www-data, after installing
 * the IRIOS Media module). PrestaShop's console installs a module for the default shop only.
 *
 *   php enable-module.php <module name>
 */
if (PHP_SAPI !== 'cli') {
    exit(1);
}
define('_PS_ADMIN_DIR_', getcwd() . '/admin-cli');
require getcwd() . '/config/config.inc.php';

$module = Module::getInstanceByName((string) ($argv[1] ?? ''));
if (!$module) {
    fwrite(STDERR, "Module not found\n");
    exit(1);
}
Shop::setContext(Shop::CONTEXT_ALL);
$module->enable(true);
// Its hooks in every shop too
foreach (Shop::getShops(false, null, true) as $idShop) {
    foreach ((array) $module::HOOKS as $hook) {
        $module->registerHook($hook, [(int) $idShop]);
    }
}
echo $module->name, " enabled in shops ", implode(', ', Shop::getShops(false, null, true)), "\n";
