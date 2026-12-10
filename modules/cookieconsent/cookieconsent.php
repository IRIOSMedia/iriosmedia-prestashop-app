<?php
/**
 * Cookie consent banner with Google Consent Mode v2, as a real store would have one.
 *
 * It shows the CookieConsent banner (https://github.com/orestbida/cookieconsent, v3, MIT) and tells Google Consent
 * Mode v2 what the shopper chose:
 * - every page starts with a consent "default" of denied, in the page head, before any other script;
 * - when the shopper answers, and on every later page with the answer kept in the `cc_cookie` cookie, it sends a
 *   consent "update" with `ad_storage`, `ad_user_data` and `ad_personalization` granted or denied.
 *
 * The IRIOS Media module, with its consent set to Google Consent Mode v2, reads those commands from `dataLayer`, like
 * any other Google tag. The banner is in English in every language of the store.
 *
 * bin/setup.sh copies this folder into the store, installs it and enables it in every shop.
 */
if (!defined('_PS_VERSION_')) {
    exit;
}

class CookieConsent extends Module
{
    /** The hooks it uses; docker/prestashop/enable-module.php registers them in every shop. */
    const HOOKS = ['displayHeader', 'displayFooter'];

    /** The library's version, in views/js/vendor and views/css/vendor. */
    const LIBRARY_VERSION = '3.3.1';

    public function __construct()
    {
        $this->name = 'cookieconsent';
        $this->tab = 'front_office_features';
        $this->version = '1.0.0';
        $this->author = 'Test store';
        $this->need_instance = 0;
        $this->ps_versions_compliancy = ['min' => '8.1.0', 'max' => _PS_VERSION_];
        $this->bootstrap = true;
        parent::__construct();
        $this->displayName = 'Cookie consent (Google Consent Mode v2)';
        $this->description = 'Cookie banner (CookieConsent v3) that sends the shopper\'s choice as Google Consent Mode v2.';
    }

    public function install()
    {
        return parent::install() && $this->registerHook(self::HOOKS);
    }

    /**
     * The consent default, inline at the top of the page head so that it comes before any tag that reads it, and the
     * banner's files at the end of the page.
     */
    public function hookDisplayHeader()
    {
        $controller = $this->context->controller;
        $controller->registerStylesheet(
            'cookieconsent-library',
            'modules/' . $this->name . '/views/css/vendor/cookieconsent.css',
            ['media' => 'all', 'priority' => 150, 'version' => self::LIBRARY_VERSION]
        );
        $controller->registerJavascript(
            'cookieconsent-library',
            'modules/' . $this->name . '/views/js/vendor/cookieconsent.umd.js',
            ['position' => 'bottom', 'priority' => 150, 'version' => self::LIBRARY_VERSION]
        );
        $controller->registerJavascript(
            'cookieconsent-config',
            'modules/' . $this->name . '/views/js/consent.js',
            ['position' => 'bottom', 'priority' => 151, 'version' => $this->version]
        );

        // Denied until the shopper answers. wait_for_update gives the banner time to send the answer it kept before
        // Google tags fire.
        return "<script>\n"
            . "window.dataLayer = window.dataLayer || [];\n"
            . "window.gtag = window.gtag || function () { window.dataLayer.push(arguments); };\n"
            . "window.gtag('consent', 'default', {\n"
            . "  ad_storage: 'denied', ad_user_data: 'denied', ad_personalization: 'denied',\n"
            . "  analytics_storage: 'denied', functionality_storage: 'denied', personalization_storage: 'denied',\n"
            . "  security_storage: 'granted', wait_for_update: 500\n"
            . "});\n"
            . "</script>\n";
    }

    /** A link to change the answer later, as the law asks: it opens the preferences. */
    public function hookDisplayFooter()
    {
        return '<p class="cookieconsent-link text-center"><a href="#" data-cc="show-preferencesModal">Cookie preferences</a></p>';
    }
}
