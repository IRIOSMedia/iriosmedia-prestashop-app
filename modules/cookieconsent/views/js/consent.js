/**
 * The cookie banner (CookieConsent v3) and its Google Consent Mode v2 update.
 *
 * The page head already set the consent default (all denied but security_storage). Here, on the shopper's first
 * answer, on every later page (the answer is kept in the cc_cookie cookie) and whenever they change it, a consent
 * update says what each Google consent type is now. Advertising covers ad_storage, ad_user_data and ad_personalization;
 * the shopper can switch each one in the preferences.
 */
(function () {
  'use strict';

  var CC = window.CookieConsent;
  if (!CC) {
    return;
  }
  window.dataLayer = window.dataLayer || [];
  var gtag = window.gtag || function () {
    window.dataLayer.push(arguments);
  };

  var ANALYTICS = 'analytics';
  var ADVERTISING = 'advertisement';
  var FUNCTIONALITY = 'functionality';

  function state(service, category) {
    return CC.acceptedService(service, category) ? 'granted' : 'denied';
  }

  function updateConsent() {
    gtag('consent', 'update', {
      ad_storage: state('ad_storage', ADVERTISING),
      ad_user_data: state('ad_user_data', ADVERTISING),
      ad_personalization: state('ad_personalization', ADVERTISING),
      analytics_storage: state('analytics_storage', ANALYTICS),
      functionality_storage: state('functionality_storage', FUNCTIONALITY),
      personalization_storage: state('personalization_storage', FUNCTIONALITY),
      security_storage: 'granted'
    });
  }

  CC.run({
    guiOptions: {
      consentModal: { layout: 'box wide', position: 'bottom left' },
      preferencesModal: { layout: 'box' }
    },
    onFirstConsent: updateConsent,
    onConsent: updateConsent,
    onChange: updateConsent,
    categories: {
      necessary: { enabled: true, readOnly: true },
      functionality: {
        services: {
          functionality_storage: { label: 'Remember your settings, such as language' },
          personalization_storage: { label: 'Personalised content, such as recommendations' }
        }
      },
      analytics: {
        services: {
          analytics_storage: { label: 'Visit statistics' }
        }
      },
      advertisement: {
        services: {
          ad_storage: { label: 'Store advertising cookies' },
          ad_user_data: { label: 'Send your data to advertising partners' },
          ad_personalization: { label: 'Personalised advertising' }
        }
      }
    },
    language: {
      default: 'en',
      translations: {
        en: {
          consentModal: {
            title: 'We use cookies',
            description: 'We use cookies to run the store and, if you agree, to measure visits and show you '
              + 'advertising that is relevant to you, including sponsored products, banners and push notifications. '
              + 'You can change your choice at any time from "Cookie preferences" at the bottom of every page.',
            acceptAllBtn: 'Accept all',
            acceptNecessaryBtn: 'Reject all',
            showPreferencesBtn: 'Manage preferences'
          },
          preferencesModal: {
            title: 'Cookie preferences',
            acceptAllBtn: 'Accept all',
            acceptNecessaryBtn: 'Reject all',
            savePreferencesBtn: 'Save my choices',
            closeIconLabel: 'Close',
            serviceCounterLabel: 'Service|Services',
            sections: [
              {
                title: 'Your choices',
                description: 'Choose which cookies we may use. Strictly necessary cookies are always on.'
              },
              {
                title: 'Strictly necessary',
                description: 'Needed for the store to work: your cart, your session and this choice.',
                linkedCategory: 'necessary'
              },
              {
                title: 'Functionality',
                description: 'Remember your settings and personalise what you see in the store.',
                linkedCategory: FUNCTIONALITY
              },
              {
                title: 'Analytics',
                description: 'Count visits and see how the store is used, to improve it.',
                linkedCategory: ANALYTICS
              },
              {
                title: 'Advertising',
                description: 'Show you advertising that is relevant to you (sponsored products, banners and push '
                  + 'notifications) and measure it. Without it you still see advertising, but not based on you.',
                linkedCategory: ADVERTISING
              }
            ]
          }
        }
      }
    }
  });
})();
