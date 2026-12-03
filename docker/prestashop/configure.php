<?php
/**
 * Brings an installed store in line with .env (bin/setup.sh runs it inside the prestashop container, as www-data).
 * Safe to run again: each step checks what is already done.
 *
 *   php configure.php <shop domain> <classic domain or ""> <https: 1 or 0> <languages: en,es>
 *
 * - the main shop at the shop domain, with the Hummingbird theme;
 * - friendly URLs on, HTTPS on every page when the store uses HTTPS;
 * - the languages, downloaded from PrestaShop (the first one is the default);
 * - with a classic domain: multistore on and a second shop "Classic" with the Classic theme and the same catalog.
 */
if (PHP_SAPI !== 'cli') {
    exit(1);
}
define('_PS_ADMIN_DIR_', getcwd() . '/admin-cli');
require getcwd() . '/config/config.inc.php';

// Some steps (installing a language) need PrestaShop's Symfony kernel, as in the back office: AdminKernel in
// PrestaShop 9, AppKernel in PrestaShop 8
global $kernel;
foreach (['AdminKernel', 'AppKernel'] as $kernelClass) {
    $file = getcwd() . '/app/' . $kernelClass . '.php';
    if (is_file($file)) {
        require_once $file;
        $reflection = new ReflectionClass($kernelClass);
        if (!$reflection->isAbstract()) {
            $kernel = new $kernelClass('prod', false);
            $kernel->boot();
            break;
        }
    }
}

$shopDomain = (string) ($argv[1] ?? '');
$classicDomain = (string) ($argv[2] ?? '');
$https = ($argv[3] ?? '1') === '1';
$languages = array_values(array_filter(array_map('trim', explode(',', (string) ($argv[4] ?? 'en')))));

function say(string $text): void
{
    echo $text, "\n";
}

$context = Context::getContext();
$context->shop = new Shop((int) Configuration::get('PS_SHOP_DEFAULT'));
$context->employee = new Employee(1);

// --- Addresses and HTTPS ----------------------------------------------------------------------------------------
function setShopUrl(int $idShop, string $domain): void
{
    $id = (int) Db::getInstance()->getValue('SELECT id_shop_url FROM ' . _DB_PREFIX_ . 'shop_url WHERE id_shop = ' . $idShop . ' AND main = 1');
    $url = new ShopUrl($id ?: null);
    $url->id_shop = $idShop;
    $url->domain = $domain;
    $url->domain_ssl = $domain;
    $url->physical_uri = '/';
    $url->virtual_uri = '';
    $url->main = 1;
    $url->active = 1;
    $url->save();
}

setShopUrl((int) Configuration::get('PS_SHOP_DEFAULT'), $shopDomain);
Configuration::updateGlobalValue('PS_SHOP_DOMAIN', $shopDomain);
Configuration::updateGlobalValue('PS_SHOP_DOMAIN_SSL', $shopDomain);
Configuration::updateGlobalValue('PS_SSL_ENABLED', $https ? 1 : 0);
Configuration::updateGlobalValue('PS_SSL_ENABLED_EVERYWHERE', $https ? 1 : 0);
Configuration::updateGlobalValue('PS_REWRITING_SETTINGS', 1);
say("Main shop at $shopDomain (HTTPS: " . ($https ? 'yes' : 'no') . ')');

// --- Languages --------------------------------------------------------------------------------------------------
foreach ($languages as $iso) {
    if (!Language::getIdByIso($iso)) {
        $errors = [];
        Language::downloadAndInstallLanguagePack($iso, _PS_VERSION_, $errors);
        if (!Language::getIdByIso($iso)) {
            fwrite(STDERR, "Language $iso could not be installed: " . implode(' ', (array) $errors) . "\n");
            exit(1);
        }
        say("Language $iso installed");
    }
    $language = new Language((int) Language::getIdByIso($iso));
    if (!$language->active) {
        $language->active = 1;
        $language->save();
    }
}
if ($languages !== []) {
    Configuration::updateGlobalValue('PS_LANG_DEFAULT', (int) Language::getIdByIso($languages[0]));
}

// --- Second shop with the Classic theme ---------------------------------------------------------------------------
if ($classicDomain !== '') {
    Configuration::updateGlobalValue('PS_MULTISHOP_FEATURE_ACTIVE', 1);
    $id = (int) Db::getInstance()->getValue('SELECT id_shop FROM ' . _DB_PREFIX_ . "shop WHERE name = 'Classic'");
    if (!$id) {
        $shop = new Shop();
        $shop->name = 'Classic';
        $shop->id_shop_group = (int) $context->shop->id_shop_group;
        $shop->id_category = (int) $context->shop->id_category;
        $shop->theme_name = 'classic';
        $shop->color = '';
        $shop->active = 1;
        if (!$shop->add()) {
            fwrite(STDERR, "The Classic shop could not be created\n");
            exit(1);
        }
        $id = (int) $shop->id;
        say("Shop Classic created (id $id)");
    }
    // The same catalog, languages, carriers, payment modules… as the main shop, until it has them (a run that
    // stopped halfway is completed by the next one). PrestaShop's copy reads the categories of the new shop from the
    // back office form (categoryBox): all of them
    if (!(int) Db::getInstance()->getValue('SELECT COUNT(*) FROM ' . _DB_PREFIX_ . 'product_shop WHERE id_shop = ' . $id)) {
        $_POST['categoryBox'] = array_map('intval', array_column(
            Db::getInstance()->executeS('SELECT id_category FROM ' . _DB_PREFIX_ . 'category'),
            'id_category'
        ));
        $tables = [];
        foreach (array_keys(Shop::getAssoTables()) as $table) {
            $tables[$table] = true;
        }
        (new Shop($id))->copyShopData((int) Configuration::get('PS_SHOP_DEFAULT'), $tables);
        say('Catalog and settings of the main shop copied to the Classic shop');
    }
    $shop = new Shop($id);
    $shop->theme_name = 'classic';
    $shop->save();
    setShopUrl($id, $classicDomain);
    say("Classic shop at $classicDomain");
}

Tools::generateHtaccess();
Tools::clearSf2Cache();
say('Done');
