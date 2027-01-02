# Portfolio prototype

A page to press, to go with the issue that links here. The balances are made up, it connects to no wallet, and it isn't finished code.

From the repo:

```
cd dapp && python3 -m http.server 8000
```

Then open http://localhost:8000/prototypes/portfolio/

- **Show private balances** clears the water. **Hide** darkens it again.
- **Make private** lets the TAC go: it floats while it confirms, then sinks.
- **Move to Starfish** takes it deeper.
- **Claim** sends the farm's bubbles up.
- On the left, or at the bottom on a phone: **New wallet** is the empty page, and **After Jan 24** is the farm once it stops paying. Its bubbles stop too.

A button moves the whole balance. The real page would ask how much.

`shore.js` is the page, and `page.css` its styles. The water, the starfish and the sunken coin are `starfish/glyph/`, used as it is. Colours, fonts and token marks are the site's, light and dark. With reduced motion on, nothing moves and the numbers simply change.
