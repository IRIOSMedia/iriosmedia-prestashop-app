# Connecting the store to IRIOS Media

`bin/setup.sh` installs the IRIOS Media module but leaves it off: the store works as without it until you fill in its
settings. This guide connects each shop to its IRIOS Media store. The module's own
[README](https://github.com/IRIOSMedia/iriosmedia-prestashop#readme) explains every setting in detail.

## 1. What IRIOS Media gives you

For each shop (Hummingbird and Classic are two stores in IRIOS Media):

- the IRIOS Media domain and the Store ID;
- the ad unit ID and auth of each ad unit: `sponsored-products`, the Display ones (`plp-top`, `plp-top-mobile`,
  `pdp-main`…, `home-main`…) and `push`.

## 2. Fill in the module

In the back office, choose the shop at the top (with two shops), then Modules → Module Manager → IRIOS Media →
**Configure**:

1. **General:** Enable IRIOS Media, the IRIOS Media domain, the Store ID. Consent: **Google Consent Mode v2** (the
   default). The store's cookie banner (the `cookieconsent` module, installed by `bin/setup.sh`) sends the shopper's
   choice that way; IRIOS Media counts it as consent when the shopper accepts Advertising.
2. **Sponsored Products:** one row per position, with the `sponsored-products` ad unit.
3. **Display:** one row per placement, with its position. For the home page, choose Manual only and place them by
   hand: Modules → Module Manager → **Custom text block** (ps_customtext) → Configure, and add
   `<div data-irios-display="home-main"></div><div data-irios-display="home-main-mobile"></div>` in its text (in the
   source code view of the editor).
4. **Push Notifications:** the `push` ad unit. Send IRIOS Media the path `/irios-sw` to set it as the store's service
   worker.

Save, and clear the cache (Advanced Parameters → Performance → Clear cache).

## 3. Give the sync service access

1. Advanced Parameters → **Webservice** → **Enable PrestaShop's webservice** → Save.
2. **Add new webservice key** → **Generate**; Key description `IRIOS Media`; in Permissions, only **View (GET)** of
   **iriosmedia**; with two shops, tick both in Shop association → Save.
3. Check it from the server: `curl -u "<key>:" https://<shop domain>/api/iriosmedia/v1/sync` answers JSON with the
   Store ID of that shop (add `?id_shop=2` for the Classic shop).

Send IRIOS Media through a secure channel: each shop's URL and id (`1` Hummingbird, `2` Classic), the Webservice key
and the service worker path `/irios-sw`.

## 4. Check it

The cookie banner shows on the first visit. **Accept all** (or switch on Advertising in **Manage preferences**) gives
consent; **Reject all**, or switching Advertising off later from **Cookie preferences** at the bottom of the page,
withdraws it. In the browser console, `dataLayer` shows the `consent` `default` and `update` commands.

On each shop, with consent given: the page source has `id="irios-config"`, the browser calls
`module/iriosmedia/context` and the IRIOS Media domain, a search shows the sponsored products, and
`https://<shop domain>/irios-sw` answers JavaScript.
