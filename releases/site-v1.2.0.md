# 🌐 Gear Trail website 1.2.0

## 🆕 New
- **Publish guide:** when your guide is finished, press **Publish guide** on the Submit step. It copies your guide and opens a page on GitHub: paste and press Create. Gear Trail checks it automatically, and if it passes it's in the guide list in a minute or two, with your name on it. No waiting for a review.
- **Search by creator:** the All guides list has a search box. Type a name to see only that person's guides.

## 🔎 Better item finding
- The prompt the site writes for Claude now asks for every item and quest as a Wowhead link with its ID.
- When you import a Claude guide, the site finds each item by its link or ID first, then its exact name, then a tidied-up name (curly quotes, dashes, brackets), then a close match for a small typo. Close matches are listed in the checks so you can make sure they're right.
- **Item not found?** A box appears under it: paste the item's Wowhead link or ID and it goes into the code.

Thanks to kaiswood for reporting the "Item not found" problem.

Open the site: https://jemxas.github.io/Gear-Trail/
