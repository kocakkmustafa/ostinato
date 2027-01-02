# Cancel and refund help (draft, OS-52)

Help texts in Turkish and English for the two stores. Draft only, **NOT APPROVED**, not used by the app.
The sentences are in `sentences.md`.

## Sources (read 2027-01-02)

The store sites could not be opened from the build machine. Each source was read through
web search excerpts of the official page, **not the page itself**. No publication date was seen.

| id | Official page |
|---|---|
| S1 | Apple, cancel a subscription: https://support.apple.com/en-us/118428 |
| S2 | Apple, request a refund: https://support.apple.com/en-us/118223 |
| S3 | Google Play, cancel a subscription (Android): https://support.google.com/googleplay/answer/7018481?hl=en&co=GENIE.Platform%3DAndroid |
| S4 | Google Play, cancel a subscription (computer): https://support.google.com/googleplay/answer/7018481?hl=en&co=GENIE.Platform%3DDesktop |
| S5 | Google Play, request a refund and refund policy: https://support.google.com/googleplay/answer/15574897?hl=en and https://support.google.com/googleplay/answer/15574908?hl=en |

## To check before the texts are used

1. Open S1 to S5 and compare every step.
2. S1 says cancelling differs slightly in some countries, Türkiye among them. The excerpts did not
   say how. Read that part in particular.
3. Button and menu names, above all the Turkish ones, were not seen on a phone.
4. No sentence states a legal right of withdrawal: none was checked.

## For the joining step (ORD-OSTINATO-077)

- The app already links to the store's subscription page and refund page
  (`lib/app/ostinato_membership_page.dart`). The Google refund link there is
  `answer/2479637`; S5 are the pages found today. Check that the old link still lands well.
- G8 needs the app's existing support contact next to it.
- The sentences need the other 12 languages once they are approved.
