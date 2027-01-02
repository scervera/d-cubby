# Design system

How the web UI (`apps/web`) is styled. The look is media-first: flat neutral surfaces, no blur, no gradients, one accent (Deep teal), and thumbnails with as little chrome as possible. Dark is the primary theme; light must work equally well. The accent colours match D-cubby for Mac; where they differ from www.d-cubby.com, the apps' values are right. In dark mode people can choose another accent and a glow around thumbnails: see [The dark mode colour](#the-dark-mode-colour).

## Rules

1. **No colour values in components.** Colours live in `src/app/tokens.css` and nowhere else. Components use the utilities generated from them (`bg-surface`, `text-muted`, `border-line`, …).
2. **No `dark:` variants.** Token utilities change with the theme by themselves.
3. **Use the shared components** in `src/components/ui/` and `src/components/forms/fields.tsx` before writing markup for a button, input, dialog, panel, badge, menu, spinner or table.
4. **One primary button per view.** Everything else is `secondary` or `ghost`. Destructive actions are `danger-ghost` in lists and toolbars, and `danger` only on the button that confirms.
5. **The accent never touches media.** Controls drawn over an image sit on a neutral `bg-scrim` chip with `text-on-scrim`. Selection is an accent outline with an offset, not a tint. Frames drawn on an image (crop, faces) are white (`on-scrim`) with a `scrim` edge. The one exception is the thumbnail glow in dark mode (`thumb-shadow`).
6. **Depth comes from surface colour, not shadows.** The only shadow is `shadow-overlay`, for things that float: menus, dialogs, toasts. `thumb-shadow` is the one exception: a neutral grey shadow in light mode (never coloured) and the glow in dark mode, only on thumbnails in the grid and the recycle bin: never on list rows, panels or buttons.
7. **Motion is colour and opacity only**, 100–200ms. No lift, scale or slide on hover.
8. **Focus is global.** `:focus-visible` draws the outline for every element; do not add `focus:ring-*` or `focus:outline-none`.

`npm run lint:tokens` (in `apps/web`) fails on hex colours, Tailwind palette classes (`slate-500`, `bg-white`), `dark:`, gradients, blur, ad-hoc focus rings and arbitrary z-indexes. A line that must keep a literal (a colour the user chose, a white/black preview backdrop) is exempted with a `palette-ok` comment on that line.

## Tokens

| Utility suffix | Use |
|---|---|
| `canvas` | Page background |
| `surface` | Panels, sidebar, header, inputs |
| `raised` | Menus, dialogs, toasts |
| `sunken` | Thumbnail wells, progress tracks, log panes, neutral badges |
| `hover` | Hover fill, and the current item in navigation |
| `line` / `line-strong` | Dividers and panel borders / borders of inputs and other controls |
| `fg` / `muted` / `subtle` | Primary text / secondary text / metadata and placeholders |
| `accent`, `accent-hover` | Primary button fill, selection, selected tags and filters, the name of a selected thumbnail. Never text: use `accent-text` |
| `accent-text`, `accent-subtle` | Links, icons and other accent-coloured text / removable tags, info notes, hover fill of secondary buttons |
| `accent-line` | Border of accent chips and icon tiles |
| `on-accent` | Text on `accent` fills. White on Deep teal (4.5:1, nothing to spare: don't lower its opacity), near-black on a light colour the person chose: never use a fixed white on the accent |
| `danger`, `danger-hover`, `danger-text`, `danger-subtle` | Destructive actions and errors |
| `on-danger` | Text on `danger` fills (white in both themes) |
| `warning`, `warning-text`, `warning-subtle` | Warnings |
| `success`, `success-text`, `success-subtle` | Success |
| `backdrop` | Behind a dialog |
| `scrim`, `on-scrim` | Behind and on controls drawn over media |

In dark mode the page background (`canvas`) is charcoal `#1E1E1E`, a pure grey, and the other surfaces and lines are lighter or darker steps of it. If you change it, move them all together, update `DARK_SURFACE` in `src/lib/appColor.ts` and the colours in `src/app/manifest.ts`, and check the contrast again. The focus outline uses `accent-text` in dark mode, because the accent is too dark against panels.

Use them with any colour utility: `bg-surface`, `text-muted`, `border-line-strong`, `divide-line`. A bare `border` is already `line`.

Success green is close to the teal accent, so a success state always has an icon or a label, never colour alone. Solid `success` and `warning` fills are for bars and dots only. For a label, use the `-text` colour on the `-subtle` background (the `Badge` tones do this).

### The dark mode colour

Light mode always uses Deep teal `#14857A`. In dark mode it is the default, and the person can choose another colour under My account → Dark mode. The choice is kept per browser in localStorage (`appColor`, `appColorSaved`, `thumbGlow`), like the theme.

`src/lib/appColor.ts` derives the accent family from the chosen colour (lightened until it has 3.5:1 on `#1E1E1E`, with white or near-black text) and sets it as `--user-*` variables on `<html>`. Only the `.dark` block in `tokens.css` reads them, so light mode can't change. An inline script in `app/layout.tsx` sets them before first paint from the source of `userColorVariables`, so that function must stay self-contained.

In dark mode `thumb-shadow` puts the glow on a thumbnail, in the colour exactly as chosen; strength, blur, spread and offset are settings. In light mode it is a fixed grey shadow. Add `thumb-shadow-small` on small thumbnails (the recycle bin's 40px ones) for a smaller light shadow; the glow stays the same. It is painted behind everything in the nearest `isolate` ancestor (the page content, or the recycle bin's table), so it can't cover neighbours or text, and it fades out under the pointer. Check a change with Deep teal, Gold, White and Purple.

Other tokens:

- **Radius:** `rounded-tile` (10px: thumbnails in a grid, as in the Mac app), `rounded-thumb` (6px: small thumbnails in lists, menu items), `rounded-control` (8px: buttons, inputs), `rounded-card` (12px: panels, menus), `rounded-dialog` (16px). Badges and filter chips are pills (`rounded-full`).
- **Stacking:** `z-header`, `z-drawer`, `z-dropdown`, `z-modal`, `z-toast`. Dialogs are portaled and stack in the order they open.
- **Type:** Geist Sans for everything, with `text-meta` (small, tabular figures, `subtle`) for sizes, dimensions, dates and counts; Geist Mono (`font-mono`) only for paths, file names, commands, logs and identifiers. Weight 600 for headings and primary buttons, 500 for other buttons and the current navigation item. Page titles are `text-2xl font-semibold tracking-tight`; section titles `text-sm font-semibold`; body `text-sm`. No uppercase letter-spaced labels. Links inside text are `accent-text`, underlined with `underline-offset-3`.

Both fonts are bundled (`src/fonts/`, SIL Open Font License); the app makes no font requests.

## Components

| Component | File | Notes |
|---|---|---|
| `Button`, `IconButton`, `ButtonLink`, `buttonClass` | `ui/Button.tsx` | Variants `primary`, `secondary`, `ghost`, `danger`, `danger-ghost`; sizes `sm`, `md`. `IconButton` requires `aria-label`. |
| `TextField`, `TextAreaField`, `SelectField`, `CheckField`, `FormError`, `inputClass`, `inputClassSm`, `labelClass`, `hintClass` | `forms/fields.tsx` | `CheckField` is a checkbox or radio with its label. Use the `*Class` exports for a bare control. |
| `Modal` | `ui/Modal.tsx` | The only dialog. Traps focus, locks scroll, closes on Escape. Put form buttons in `footer` and link them with the `form` attribute. `bare` gives a chrome-less full-screen layer. |
| `ConfirmDialog` | `shared/ConfirmDialog.tsx` | Confirmation for irreversible actions. |
| `Panel`, `PageHeader`, `EmptyState`, `Stat` | `ui/Panel.tsx` | Every page starts with `PageHeader`. |
| `Badge` | `ui/Badge.tsx` | Tags, statuses, counts. Tones `neutral`, `accent`, `success`, `warning`, `danger`. |
| `Menu`, `MenuItem` | `ui/Menu.tsx` | Action dropdowns; keyboard navigable. |
| `LanguageMenu` | `ui/LanguageMenu.tsx` | The language switcher in the top bar and on signed-out pages (`AuthCard`; `languageMenu={false}` hides it). Saves to the profile when signed in, otherwise to the `NEXT_LOCALE` cookie. |
| `SegmentedControl` | `ui/SegmentedControl.tsx` | A choice that applies immediately (view mode, thumbnail size). |
| `Spinner`, `LoadingBlock`, `PageSpinner` | `ui/Spinner.tsx`, `ui/PageSpinner.tsx` | |
| `TABLE` | `ui/table.ts` | Class names for tables. |

A form in a dialog:

```tsx
const formId = useId()
<Modal
  title={t('form.createTitle')}
  onClose={onClose}
  footer={
    <>
      <Button variant="secondary" onClick={onClose}>{tCommon('cancel')}</Button>
      <Button type="submit" form={formId} loading={saving}>{t('form.create')}</Button>
    </>
  }
>
  <form id={formId} onSubmit={handleSubmit} className="space-y-4">
    <TextField id="name" label={t('form.nameLabel')} value={name} onChange={(e) => setName(e.target.value)} required />
  </form>
</Modal>
```

## Checking a change

Run in `apps/web`:

- `npm run lint:tokens` for the rules above.
- `npm run shots` to photograph every screen in both themes at desktop and phone width into `screenshots/` (git-ignored). It needs `bin/dev` running and an owner or admin token:

  ```sh
  export SHOTS_TOKEN=$(cd ../api && bin/rails runner 'puts AuthToken.issue(User.find_by(role: "owner"))')
  npm run shots
  ```

  The first run adds sample files, a smart folder, a group and a drop zone, all named `shots-…`. `SHOTS_ONLY=library` limits the run to screens whose name contains that text; `SHOTS_LABEL=before` writes to `screenshots/before/`. `SHOTS_APP_COLOR='#FFC65C'` and `SHOTS_GLOW='{"blur":40,"spread":20}'` set the dark mode colour and glow. Each folder also gets `contrast.json`, listing any text that fails WCAG AA contrast.

Do not run `npm run build` while `bin/dev` is running: both write to `.next` and the dev server breaks until it is restarted with that folder removed.
