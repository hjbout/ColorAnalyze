# ColorAnalyze

macOS app that finds the dominant colors in a photo as a starting point for color grading in DxO PhotoLab.

- **Left** – the photo with numbered markers on the dominant color areas. Drag a marker to sample another spot, double-click to add one, select + ⌫ to remove. Let go of the selection with **Esc** (*Analysis ▸ Deselect Color*), by clicking anywhere on the photo pane or the wheel that is not a marker (also the grey beside the photo), or by ⌘-clicking the selected row in the list.
- **Sample size** – a color is the average of a disc around its marker (1.5% of the photo's short side by default). Select a color and set **Sample size** (0.3–5%, double-click resets) to average over less of a small detail or more of a grainy area; the dashed ring on the zoomed photo shows the disc. It is saved per marker in the session.
- **Middle** – per color: hex (copy), RGB, HSL, coverage %, DxO HSL channel, Color Grading tonal range, and the hue shift that puts it on the harmony.
- **Right** – HSB color wheel (hue = angle, red at 3 o'clock, counter-clockwise; saturation = radius) with the same markers, sized by coverage, and an L* strip split into Shadows / Midtones / Highlights. Select a color and the others step back, its target appears on the rim, and the strip makes room for its **Saturation** slider. The **View** menu at the corner of the wheel holds everything about how it looks (see *What the wheel shows*). Below them three tabs, in working order (⌥⌘1–3): **Prepare** (is the photo ready for color? white balance, tone, subject), **Look** (what should it become? intention, harmony, style, amount) and **PhotoLab** (what to set there: Color Grading with Export Preset, Light palette, HSL, local adjustments). See *The three tabs*. A ⚠︎ on a tab marks a warning inside it.
- **Layouts** – the layout buttons in the toolbar divide the window (remembered). **Large Wheel** (W, or **View ▸ Large Color Wheel**) hides the color list and the tabs and gives the wheel what the window's height allows, with the lightness strip (or the Saturation of the selected color) and Amount under it and the photo beside it; W again goes back to the standard layout. **Focus Preview** (⌥⌘P) gives the whole window to the photo.

New here? Start with the [tutorial](docs/TUTORIAL.md) (Dutch, with a sample photo).

**Pasting a photo**: besides opening or dropping a file, **Edit ▸ Paste** (⌘V) opens the picture on the clipboard. A photo copied in the Finder is opened from where it is; copied image data (a screenshot, a picture from a browser) is only held in memory and shown as *Pasted photo*: no file is written, so there is no saved session, no entry in the recents and no previous or next photo. Exports, the graded photo included, work as usual. In a text field ⌘V pastes text as usual.

## Series consistency

For a set of photos that should look like one series (a shoot, a portfolio, a wedding): **Series** in the toolbar, **Series ▸ Show Series Window** (⇧⌘S) or **Series ▸ Analyze Series…** (⌥⌘O) opens a second window; add photos with **Add Photos** or drop them on it. **A whole folder** works too: **Series ▸ Analyze Folder…** (⌥⇧⌘O), a folder chosen in *Add Photos*, or a folder dropped on the window adds every photo directly in it (JPEG, PNG, HEIC, TIFF and camera RAW; sidecars such as `.dop` and `.xmp`, hidden files and subfolders are skipped), sorted like in Finder (IMG_2 before IMG_10). Command line: `--series /path/to/folder`. A big RAW folder takes a while: RAW decoding is the slow part, and the window shows the progress. Each photo is analyzed like in the main window (3–10 colors, optional subject weighting), then:

- **Shared palette** (right): the dominant colors of all photos clustered into 2–12 recurring colors (every photo counts equally), with share of the series, DxO channel / tonal range and **presence** — in how many photos a color near it occurs. A color that is in only a few photos is not part of the series' look.
- **Per photo** (left): the photo's palette as a strip, a **consistency score** (100 = its colors coincide with the shared palette; Δ is the mean OKLab distance), the share without a counterpart in the palette (a unique subject, a different location) and — when at least 60 % of the photo matches — a **starting point for aligning it**: *Hue +8° · Saturation +4% · Lightness −2* (hue in sRGB degrees, saturation as chroma change, lightness in L* points; positive saturation/lightness = the photo is less saturated / darker than the series). A photo that matches less is marked *too different*, because nearest-color pairs stop following the same hue family. The numbers are averages over the matched colors, so treat them as a global starting point; check per color in the main window.
- **Wheel** (middle): the shared palette as numbered badges and every photo's colors as small dots (RGB, RYB, DxO, OKLCH, CIELAB, Munsell or Itten wheel). Select a photo to see its dots on top with dashed links to the palette colors they were matched with.
- **Sort by Score** lists the least consistent photos first. Double-click a photo (or *Open in Analyzer*) to continue in the main window; right-click for *Show in Finder* / *Remove*.
- **Export**: *Overview as PNG* (⌃⇧⌘E, or **Series ▸ Export Series Overview as PNG…**), *Series as JSON* (settings, palette, per-photo scores and colors), *Shared Palette as CSV*, *Photo Table as CSV*, with a *CSV for Excel (;)* switch.

The **PNG overview** is one 3616 px wide image: the shared palette (two columns, with presence), the wheel with the palette badges and every photo's colors as dots, a short reading guide, and a card for every photo (thumbnail, palette strip, score, Δ, alignment suggestion), three per row, in the order shown in the window (use *Sort by Score* first to put the outliers up front). Its height grows with the number of photos.

**Saving a series**: **Series ▸ Save Series** (⌃⌘S, or the toolbar button) writes a small JSON file (`Name.coloranalyze-series.json`) with the photo list and the settings (colors per photo, palette size, subject weighting, wheel, sort order). **Open Series…** (⌃⌘O) or dropping the file on the series window loads it again: the photos are read and analyzed anew, so the colors always match the current analysis. Each photo is stored with its absolute path *and* its path relative to the series file; if you moved the folder with the file, the photos are still found, and a photo that cannot be found is left out with a message (the title then shows *Edited*, saving forgets it). The title shows the file name, the number of photos and *Edited* while there are unsaved changes; opening another series asks first if there are. *Save Series As…* is ⌃⇧⌘S.

Command line: `ColorAnalyze --open-series saved.json [--series more.jpg …] [--save-series new.json] [--export-series …]`; a series saved this way can also be combined with `--series` photos, which are added after the saved ones.

Without a saved file the series is gone when you quit; it is quick to rebuild. Command line: `ColorAnalyze --series a.jpg b.jpg c.jpg [--series-colors 5] [--palette-size 6] [--weighting moderate] --export-series series.json|palette.csv --export-series-photos photos.csv --export-series-report overview.png`.

## Wide gamut (Display P3)

Photos exported from DxO in Display P3 or Adobe RGB contain colors that sRGB cannot represent. Earlier steps clipped them to sRGB the moment the photo was read; now the photo is converted to *extended* sRGB without clipping, so such colors keep their real value as components below 0 or above 1 and stay distinct in the analysis (two different saturated greens no longer collapse into one sRGB green). Everything in the app works on these values: clustering, shares, harmony, series, region masks.

What you see of it:

- **Swatches and markers** are drawn in Display P3, so on a P3 screen a saturated color shows its real saturation.
- **Outside sRGB**: a color outside the sRGB gamut gets an orange line *Outside sRGB · Display P3 0 255 0* in the list (and in the report and the series palette). Its hex and RGB are clipped to sRGB, the Display P3 values are what the photo actually has. The JSON export carries `displayP3: [r, g, b]` for such colors and the CSV exports add `p3_red/p3_green/p3_blue` columns when any color qualifies.
- **On the wheel** such a color sits just beyond the rim (saturation above 100 %), and its hue is that of the unclipped color. Hue and saturation readouts of in-gamut colors are unchanged.

Limits: the photo is read through macOS color management, so the result is only as good as the profile in the file (a photo without a profile is taken as sRGB; ProPhoto colors beyond Display P3 are shown at their true value in the analysis but clipped to P3 on screen). The PNG report is an ordinary sRGB image: wide-gamut swatches in it are gamut-mapped, which is why the Display P3 values are printed next to them. DxO's HSL tool works in its own wide-gamut space with its own hue axis (see *DxO hue axis* below), so hue and saturation numbers are approximations of what DxO shows.

Related fix: a color's marker is now placed in the middle of the best patches of that color instead of at the first one found, so a flat backdrop gets its marker near the middle and not in the top-left corner.

### Series palette as a reference in the main window

As soon as the series window holds photos, its shared palette is available while you work on one photo (it follows the series window live; the series is not saved, so load it first):

- **On the wheel** the palette colors show as numbered *diamonds* (dashed rim, bigger = larger share of the series) — where this photo's colors should land. Select a marker and a dashed line links it to the palette color it is closest to. Toggle with **Series palette** (*Show on wheel*, in the *Reference* row of the *Look* tab) or **Analysis ▸ Show Series Palette**; the choice is remembered.
- **Series fit** (in the *Reference* row of the *Look* tab): the photo's consistency score with the palette and the same alignment suggestion as in the series window (*To match: Hue +7° · Saturation −4% · Lightness −4*). With a graded version loaded the score of the graded photo follows (*61 → 34*) with what is still off, so you can see at once whether a grade moved the photo toward the series or away from it.
- **Per color** in the list: *Series: ≈ palette 2 (#6677FD) · hue +1° · sat +4% · L\* −4* (the nearest palette color within the match distance and what it takes to get there), *already close*, or *No close color in the series palette* (orange: a color that is not part of the series' look, or the palette has no counterpart for it).
- The **PNG report** shows the diamonds, the per-color lines and *Series fit 61 → after grading 34* in its header.

Hue shifts are in sRGB degrees; saturation is the chroma change in percent, lightness the CIE L\* change. The series palette comes from the photos you loaded, so a photo that is part of the series pulls the palette toward itself.

### Reference photo: copy the look of another photo

Instead of a series, a single photo can be the reference: **Compare ▸ Open Reference Photo…** (⌥⌘R), or **Open…** in the *Reference* row of the *Look* tab. The photo is analyzed (as many colors as the *Colors* setting) and its palette replaces the series palette, with the same display: diamonds on the wheel, a *Reference fit* score with *To match: Hue … · Saturation … · Lightness …*, a *Reference* line per color in the list (and in the PNG report), and **Reference** next to *Harmony* and *Tints* under *Aim at* (*Look* tab, *Fine-tune*): the suggested preset then aims at the reference palette instead of at the harmony. **Compare ▸ Remove Reference Photo** (or **Remove** in the *Reference* row) goes back to the series palette, if there is one.

- **Match a color with a chosen reference color**: under the *Reference fit* the *Reference* row shows the reference photo with its palette as numbered swatches. Hover a swatch, or a spot in the photo, and the area of that palette color lights up in the reference photo, so you see where it comes from. Select a color of your photo (list, marker or wheel) and click a swatch, or click a spot in the reference photo: that color is now matched with that reference color, however far away it is (the list says *→ palette 3 (#hex, chosen)*; a solid ring marks the chosen swatch, a dashed ring the automatic nearest one). Click the chosen swatch again, or use **Match Reference Color ▸ Automatic** in the right-click menu of a color (list or marker), to go back to the nearest. The choice drives the fit score, the *To match* suggestion, the Color Grading, the HSL hue turns and the preview, is part of Undo and is saved in the session (⌘S) as `referenceIndex`; it is cleared when another reference photo is opened.
- A reference photo is another scene, not another take of the same one, so a color is matched with the *nearest* reference color unless that is very far away (OKLab distance 0.30; for a series the limit is 0.12). With a reference that has little in common with the photo the hue shifts are large (−112° and the like) and the fit score is low: read that as "these looks are far apart", and choose a reference with related colors (warm sunset → another warm sunset).
- The reference stays when another photo is opened, so one reference can serve a whole batch. It is saved in the session (⌘S) as a path: opening the photo again loads the same reference, from the saved path or else from the photo's folder (a missing file is mentioned in the message and the current reference stays). It uses the *Colors* setting of the moment it was opened, without subject weighting.
- Command line: `ColorAnalyze photo.jpg --reference look.jpg [--grading-target reference] --export-report report.png --export-dxo-preset grading.preset` (`reference` is the same target as `series`).

## What the wheel shows

The **View** menu at the top right of the wheel:

- **Colors** and **Predicted Colors** (**Graded Colors** with a graded version loaded): the colors of the photo, where the grading brings them, or both. One of the two always stays on; without a preview or graded version there are only the colors.
- **Targets of All Colors**: normally only the selected color shows its target and the arc toward it. This shows them all at once.
- **Skin Tone Line** and **Pixel Scope**: see below.
- **By Saturation** or **Hue Only** (`H`): by saturation, a color sits further out the more saturated it is; with Hue Only every color moves out to the rim, so the hue of a pale color can be read.
- **Type**: the kind of wheel.
- **Explain the Wheel**: what every mark on the wheel means.

These are view settings, remembered between launches. Only the type of wheel changes the harmony.

## Pixel scope

The markers summarize the photo in a few colors; the **pixel scope** shows all of it. Every pixel is drawn on the wheel as a cloud, like a vectorscope: at its hue and HSB saturation, on the wheel that is chosen (RGB, RYB, DxO, …), so it lines up with the markers, the harmony sectors and the skin tone line. The wheel is darkened and the cloud lights up in the wheel's own colors, turning white where much of the photo sits. Brightness is on a log scale, so a small red boat next to a big blue sky still shows as its own patch.

Use it to see what the markers leave out: how far a color family spreads, whether colors fall inside the harmony sectors, and how much **separation** there is (a cloud that stays in one quadrant has little; colorists check that a graded image spans at least two). With a graded version loaded, or with *Preview on the photo* on, it shows the photo after grading, the same way the ghost markers do (*Colors* in the marker switch shows the original again, and so does holding `D`). The prediction is at amount ×1, like the predicted colors.

Toggle with **Pixel Scope** in the **View** menu of the wheel, **Analysis ▸ Show Pixel Scope** or `V`; the choice is remembered. Built from every other pixel of the 1024 px sampling copy (about 175,000 pixels) and computed in the background. Nearly black pixels fade out below HSB brightness 0.15, because their saturation is noise, and cells with less than about two pixels stay empty, so stray pixels do not speckle the wheel. Like the markers it uses HSB saturation, not chroma: a dark saturated color sits as far out as a bright one. It is not in the PNG report.

## Separation of subject and background

A harmonious photo can still have a subject that disappears into its surroundings. Colorists set **separation**, together with skin tones, first in the balance. The *Subject* row of the *Prepare* tab measures it: *Blends into background / Stands out a little / Stands out*. Unfolded it shows the mean colors of subject and background as two swatches and a line such as *The subject is lighter and warmer than the background (color Δ 1.5, lightness Δ 9.4); 87 % of it has colors that are common in the background.*

- **Subject and background** come from Vision's *foreground mask*, the "lift subject" of Photos: it outlines people, animals and objects pixel by pixel. A photo without a foreground (a landscape) uses the attention map instead, the same one as the Subject Map (`M`). That map is a soft patch around where a viewer looks, so only its core counts as subject and only what is clearly outside it as background: the edge in between covers both and counts as neither. The line under the verdict says which was used, with a **Show** link that lays it over the photo. **Analysis ▸ Show Foreground** (`F`, also in the *Subject* menu of the toolbar) darkens everything but the foreground, the way the Subject Map (`M`) does for the attention map; only one of the two is shown at a time. Without a foreground the caption under the photo says so. Both are detected for every photo, whether or not *Subject weighting* is on; a photo without either gets no line.
- **Sample photos** in [`docs/separatie/`](docs/separatie/): the same figure on three backgrounds. An orange coat on deep teal is *strong*, a rust coat on an ochre wall *moderate* (only darker), and a sand-colored coat on a sandy wall *weak*.
- **Color Δ** is the OKLab a/b distance between the mean colors of subject and background, × 100 (the difference apart from lightness). **Lightness Δ** is the difference of their OKLab lightness, × 100. *Warmer / cooler* and *more saturated / duller* compare the two groups.
- **Blends in** is the share of the subject whose color is common in the background (at least 1 % of the background within about ±0.05 L and ±0.03 a/b). It catches what the means miss: a subject in the colors of its surroundings.
- **Verdict**: *weak* when more than 60 % of the subject blends in, or when color Δ is below 3 and lightness Δ below 5; *strong* when less than 30 % blends in and color Δ is at least 8 or lightness Δ at least 15; otherwise *moderate*.
- **After grading**: with a graded version (same framing) or the preview on, a second line shows what the grading does: *Predicted: color Δ 1.5 → 4.2 · lightness Δ 9.4 → 9.4 · blends in 87 % → 61 %*, in green when the separation grows and red when it shrinks.

**Aim at ▸ Separation** turns the background's colors away from the subject's. Each color is sorted by where its pixels lie. A color mostly on the subject (at least half its pixels) is held, and so is one that is in both. A color with at most 30 % of its pixels on the subject is background, and its hue is pushed 30° further from the nearest subject hue on the OKLab hue circle, up to 90° from it, but not into the greens: a background that is not green stops at pure yellow (or, coming from the blue side, where cyan starts). A color that is that far already is left alone. Greys, protected colors and skin are held too, and the wheels also pay for a cast on greys the markers do not show. The Color Grading wheels and the HSL hue turns are then found as for the harmony, and the *Predicted* line shows whether the separation grew.

The wheels tint by tonal range, so they can only separate a subject from a background that is lighter or darker. A background in the same tonal range as the subject is turned by the HSL hue turns, as long as it is in another HSL channel: a handle turns its whole channel, so a channel with held colors in it is not turned, and the tab says so. A subject whose colors average out to grey (a red boat and a yellow jacket together) uses the hues of its colored markers. A subject with no color of its own falls back to the harmony, and the tab says so. Lightness separation is not suggested; a local adjustment in PhotoLab does that better.

The JSON export carries `separation` (verdict, contrasts, blend share, mean colors, and `after` with a graded version). Command line: `--grading-target separation`. The check is not in the PNG report.

## Skin tone line

A reference for skin on the wheel, like the skin tone line of a vectorscope: a line at sRGB hue 25° inside a faint wedge for hues 13°–37° (orange-red to orange-yellow, where skin of every complexion sits; complexions differ mostly in saturation and brightness). It follows the active wheel (RGB or RYB) and can be switched off with **Skin Tone Line** in the **View** menu of the wheel or **Analysis ▸ Show Skin Tone Line**; the choice is remembered between launches.

Colors in the list that are skin-like (hue within ±12° of the line, HSB saturation 12–78 %, brightness ≥ 28 %) get a **Skin tone** row: *In range · +9° toward yellow* (+ is toward yellow, − toward red). With a graded version loaded you also see what the grade did: *still in range*, *left the range* (red: the skin was pushed too yellow, red or magenta) or *now in range* (orange: something else, e.g. a red wall, moved into the skin band). The PNG report shows the same; the CSV/JSON exports carry `skinToneOffset` (and `after.skinToneOffset`) for skin-like colors — the `skin_tone_offset` / `after_skin_tone_offset` CSV columns appear when any color qualifies. It is a hue/saturation rule of thumb, not a skin detector: sand-colored walls, wood or cardboard qualify too, so use it together with the subject map and your own eye.

## DxO hue axis and the HSL channels

PhotoLab's *hue* — the position on the rings of its HSL tool and the Hue of the Color Grading wheels — is **not the sRGB hue**. Measured with PhotoLab 10.1 on a chart of known colors (see [Calibrating the preview](#calibrating-the-preview)): it is the HSV hue of a color in **Rec.2020 primaries**, after the sRGB tone curve (`DxOHue.hue(of:)`). Consequences:

- Pure sRGB red sits at 13.8° on PhotoLab's axis, orange (sRGB 30°) at 32°, **yellow (sRGB 60°) at 61° — already inside the fade to Green** — green at 93°, cyan at 184°, blue at 249°. How far a color is from its sRGB hue depends on its saturation (a faint red is at 5°, a saturated one at 9°, a pure one at 14°).
- Every `.dop` sidecar of PhotoLab 10.1 stores the eight slices of the HSL tool (`HSLHueSlices`, Wide Gamut pipeline) with their fade ranges — Red around 0°, Orange 36°, Yellow 52° (a narrow band), Green 104°, Cyan 186°, Blue 231°, Purple 270°, Magenta 310° — and those apply to this hue.
- **The "DxO HSL" channel of a color** is the slice it falls in on this axis, with the fades: sRGB yellow-green grass (81°) and pure sRGB yellow are both *Green* in PhotoLab, a warmer yellow (sRGB 50°) is *Yellow*, and azure (sRGB 200°) is *Blue*.
- **DxO hue values for the Color Grading preset** are the PhotoLab hue of the target tint (`DxOHue.fromSRGB`: of the pure sRGB color with that hue).
- **HSL Hue numbers** (the box below the wheel) are exact for the color at hand: the distance on this axis between the color and the same color turned by its harmony shift (`DxOHue.ringShift(of:bySRGBShift:)`).

Everything else in the app (wheel, harmony, shifts in the list, exports) stays in sRGB degrees. The slices were read from one sidecar; if a later PhotoLab version changes them, `DxOHue.slices` is the place to update. (Before this was measured the app assumed a piecewise map anchored on the slice centers; it put sRGB red at 0° and yellow at 52°, up to 14° off.)

## DxO Color Grading preset

**File ▸ Export DxO Color Grading Preset…**, the *Export ▸ DxO Color Grading Preset…* menu of the toolbar, or **Export Preset…** in the *PhotoLab* tab under the wheel writes a `.preset` file for PhotoLab's Color Grading tool. The save dialog starts in PhotoLab's own folder (`~/Library/DxO PhotoLab v10/ColorGradingPresets`, newest version that has one), where the preset then shows up in the Color Grading preset list; it is named *photo – ColorAnalyze*.

The file format is the one PhotoLab itself writes (a Lua-style table; only the Color Grading keys, with Hue / Sat / Lum for Shadows, Midtones, Highlights and Master, plus Balance). The writer reproduces a preset saved by PhotoLab byte for byte (the test compares against one: 475 bytes, LF line ends, tabs). Checked in PhotoLab 10: presets exported by ColorAnalyze appear in the *Preset* menu of the Color Grading palette, next to PhotoLab's own. Choosing one and judging the result was not tried; please check that it looks right.

What is suggested is a starting point, found with the **calibrated model** of PhotoLab's Color Grading (see [Calibrating the preview](#calibrating-the-preview)) — with the *Amount* slider of the *Look* tab (0–3, 1 as found) scaling the tints, the style and what the steering chose (the HSL hue turns follow below 1 but never turn a color past its target; at 1 the colors are as close to their targets as the grading gets them, so more than 1 is a stronger look at the cost of hue accuracy, which the prediction then reports); the search itself is limited to a Saturation of 30 per wheel (the former *Moderate*; Subtle ≈ 0.5, Strong ≈ 1.7 on the slider):

- **Harmony** (or **Series / Reference** when a palette is shown): Hue and Saturation of the three wheels are *optimized* so that the dominant colors, as the model predicts PhotoLab renders them, end up as close as possible to their target hues (the harmony's targets, or the matching palette colors). The cost is the share-weighted hue distance, plus penalties for a color that loses chroma or changes lightness, for a grey that picks up a cast (a grey with chroma 0.03 costs as much as 30° of hue error) and a small one for the saturation itself; the old rule of thumb (tint toward the target hue) is the starting point of a pattern search, so the result is never worse than it by this measure. Ranges without colors stay at 0, and when no tint within the strength improves the fit enough (1 %), nothing is suggested. It takes about a millisecond.
- **Style** (menu in the *Look* tab, remembered): a creative direction on top of the harmony. A style adds a second goal to the search: greys at the middle of a tonal range (OKLab L 0.25 for the shadows, 0.55 midtones, 0.82 highlights) should take on a cast, or be lifted, judged with the calibrated model like everything else. The basic cast has chroma 0.012 at *Moderate* (0.006 at *Subtle*, 0.02 at *Strong*), cool = blue (sRGB hue 225°), warm = orange (35°):
  - *Warm highlights, cool shadows* and *Cool highlights, warm shadows*: the highlights and the shadows get opposite casts;
  - *Teal & orange (cinematic)*: the same, with teal (190°) shadows and orange (40°) highlights at 1.6 times the cast;
  - *Warm overall* / *Cool overall*: shadows, midtones and highlights all get the cast, laid over the whole photo by the **Master** wheel (first found on its own, then the three ranges adjust the colors on top). The cast counts four times as much as in the other styles against the hue fit, so these two give up the most of it: on a photo with strong blues, *Warm overall* moves them away from their targets. The box then says so (*… with this style: the cast costs hue accuracy*). Master is the least exact wheel of the model (error 0.2–1.8 at the measured hues against an effect of 6–11, about 20 % between them; see `calibration/README.md`), so check the cast in the preview;
  - *Faded (lighter shadows)*: the darks are raised, with no cast of its own, by the **Blacks** and **Shadows** sliders of PhotoLab's *Light* palette (Selective Tone). The Color Grading wheels cannot do this: every curve of that model is zero at black. The box then shows a block *Light palette, Selective Tone: Blacks +31* with the note that these are set by hand (a Color Grading preset cannot carry them); the preview and the predicted colors include them. The search aims at a lift of OKLab L +0.07 at 0.06, +0.06 at 0.12 and +0.04 at 0.25 (at *Moderate* and up) while the greys of the midtones and highlights stay where they are, with Blacks and Shadows up to twice the strength's Saturation;
  A style trades off against the hue fit of the colors, so the predicted fit may be worse than with *Neutral* (*Warm overall* can give up most of it); it also tints or lifts a range that has no colors of its own, which *Neutral* never does. It applies to *Harmony*, *Series / Reference* and *Tints*. Command line: `--grading-style neutral|warm-highlights|cool-highlights|teal-orange|warm-overall|cool-overall|faded`.
- **Luminance and Balance** are part of the search too (Luminance of each wheel up to the strength, Balance up to ±50), but only count when they bring the colors at least 1° closer and lower the cost by 5 %; otherwise they stay at 0, because in the model they mostly trade a little hue for lightness, and a Lum of −3 is noise. In practice they are rarely used. They show in the box as *· Lum −7* and *Balance −23*, and in the preview and the preset like the rest.
- The tints are often *not* the hue of the target: PhotoLab adds a tint per channel in a wide-gamut space, so to turn a yellow-green foliage toward green the best Hue is a cyan one. That is why the box and the preview matter more than the numbers alone.
- **Predicted fit**: under the three wheels the box says how far the colors are from their targets now and after this grading (*Predicted: the colors are 15° from their target hues now, 3° after this grading*), or that no grading within the strength brings them closer.
- **Tints**: for photos without real colors (fog, dusk, black and white), where there is nothing to aim at, the faint tint each color already has is strengthened. The app chooses this by itself when there is no harmony, and says so. The target of each color is the same hue with more chroma (as much as the basic cast of a style, scaled by the strength), and the calibrated model finds the Hue and Saturation of the wheels that render it, so the wheel hue allows for PhotoLab tinting per channel; truly neutral colors (chroma below 0.006) are kept neutral. A style works here too. There is no hue to turn toward, so no hue targets to drag and no HSL suggestions, and no *Predicted* line. Hue of nearly black pixels is unreliable.

With **Preview on the photo** switched on, the predicted colors are shown where a graded version's would be: dashed ghost badges and trails on the wheel and the lightness strip, a *Predicted #hex · Δ hue · sat · L\** line per color in the list with the harmony shift and the skin tone band before → after (a skin color pushed out of the band shows in red), and *Predicted after grading* next to the harmony fit. The exaggeration ×2 / ×4 applies to the picture only, not to these numbers. The PNG report still shows only a real graded version.

Master is suggested only by the *Warm overall* and *Cool overall* styles. A creative choice such as warm highlights against cool shadows cannot be derived from a photo; use the suggestion as a base, or the *Intention* field as a reminder of what you want. Command line: `--export-dxo-preset grading.preset [--grading-amount 0-3] [--grading-target harmony|series|separation|emphasize]` (the amount option does not change your remembered setting).

**HSL: Hue per channel.** Below the Color Grading values the *PhotoLab* tab lists, per HSL channel, how far PhotoLab's Hue handle should turn so the channel's colors reach their targets (*Red Hue +29° · colors 6*). It aims like the grading above it — at the harmony, or at the reference/series palette; with *Tints* there is nothing to turn toward and the box says so. Each color's sRGB shift (the *Harmony* line in the list) is converted to degrees on PhotoLab's own ring (`DxOHue.ringShift(of:bySRGBShift:)`: where the color is on PhotoLab's axis, and where the turned color is), colors in the same channel are averaged by their share of the photo, channels that need less than 2° are left out, neutral colors never appear (they belong to White Balance and Color Grading), and a channel whose colors want shifts more than 20° apart carries a warning. Each row names the color the handle goes toward (*Red Hue +29° → orange*): a + turn moves a channel's colors to the next channel (red → orange → yellow → green → cyan → blue → purple → magenta → red), a − turn to the previous one; on PhotoLab's ring a + turn is counter-clockwise, as measured in its HSL palette. Only hue is suggested; Saturation and Luminance are yours. The conversion uses PhotoLab's own hue measure (see above), so the numbers are those of the ring, as far as a handle can be set by eye.

**Preview on the photo.** The checkbox *Preview on the photo* in the same box (or **Compare ▸ Toggle Preview of the Suggestion**, `P`) shows the photo with the suggested values applied: the Color Grading tints of the three tonal ranges and the HSL hue turns of the list above. The preview sits right of a divider you can drag (*Original | Preview*), or — with the two-icon switch in the lower left corner of the photo (it appears while the preview is on), or **Compare ▸ Show Preview Below the Original** — in a second photo below the original (the pane is halved; both show the same part of the photo at the same zoom, moving or zooming one moves both; the markers stay on the original), or — the third icon, or **Compare ▸ Preview Layout ▸ Full Pane** — alone in the whole photo pane, where **holding `D`** shows the original for as long as you hold it, as in PhotoLab. The choice is remembered. It follows the suggestion live — when you move a marker, change the amount or the aim, or choose another harmony — rendered in the background once the settings rest. *×1 / ×2 / ×4* exaggerates the tints, the Light palette and HSL Saturation and Luminance (not the hue turns; sliders stop at ±100), because a suggestion of Saturation 8 is hard to see. The preview is **calibrated against PhotoLab 10.1** (next section) and reproduces its tints and hue turns on a test chart to within about 0.5 on a scale where the effect itself is 2–5 (OKLab distance × 100); PhotoLab's rendering of a real photo can still differ — other corrections, local adjustments, the exact order of the tools — so use it to judge direction and character, such as a hue turn that changes a subject color like a red boat, and check the result in PhotoLab. With a graded version loaded the divider belongs to the comparison, and the preview is switched off.

### Calibrating the preview

The first version of the preview was a guess (a tint added in OKLab) and was, on average, further from PhotoLab than the unedited photo. It was replaced by what PhotoLab itself does, measured with the files in [`calibration/`](calibration/): a chart of 17 greys and 51 saturated patches ([`chart.jpg`](calibration/chart.jpg), generated by `makechart.swift`), opened in PhotoLab, graded in nine ways (`E1` … `E9`) and then in sixteen more for Luminance, Master, Balance and the HSL Saturation and Luminance (`F`, `R`, `B`, `H`; 16-bit TIFF exports in `calibration/exports/`, patch values in the `.csv` files, the `.dop` of the HSL experiment), and compared with the preview by `calibration/tool` (`calibration/score.sh` reruns all comparisons). What the measurements say:

- **Color Grading works per channel in linear light with Rec.2020 primaries.** Each tonal range adds, to each channel, `Saturation/100 × K(x) × n(hue)`, where `x` is that channel's own value (so a saturated red is tinted differently from a grey of the same lightness), `K` is a bump per range (0 at black and white; peaks at 0.049 / 0.134 / 0.153 for shadows / midtones / highlights, at channel values 0.08 / 0.28 / 0.63) and `n` is a direction in R, G, B that turns once around with the Hue number (the Hue *is* the HSV hue of that direction). Saturation scales it linearly (checked at 25, 50 and 75). Other RGB spaces fit worse: on saturated patches sRGB leaves an error of 14–64 % of the effect, P3 7–35 %, Rec.2020 2–7 %.
- **The HSL tool turns the Rec.2020 HSV hue** by `Σ membership × shift` over the eight slices, keeping saturation and brightness — and, unlike a plain HSV rotation, the OKLab lightness (red → orange stays equally light).
- **Luminance of a wheel** adds the same value to every channel: `Luminance/100 × L(x)`, with `L` its own bump per range (about 4 % above the Saturation bumps; negative values act about 7 % weaker). It is linear in the value (+60 and −60 mirror each other to within that 7 %).
- **Master** is a wheel of its own: not the sum of the three ranges (3–14 % above it) and not one curve either, since its red, green and blue channel each have their own curve that changes with the hue. It is therefore measured per hue and channel on the grey ramp (twelve hues: 0, 36, 58, 80, 104, 130, 160, 200, 231, 270, 312, 340) and interpolated around the circle, with Saturation scaling it; with the same tint on all three ranges PhotoLab returns exactly what Master does, at any Balance.
- **Balance does not change how much** is added, only how the three ranges divide it: the three bumps always add up to the same total, and Balance slides their division along the channel value (in `x^0.4167`, ±0.10 at ±59.4). Positive lets the highlights reach into the darks and pushes the shadows back.
- **Selective Tone** (Light palette; measured: Blacks and Shadows at +100, +50, −50 and −100; Midtones, Highlights and Whites at +100, +50 and −100; an S-curve of four of them as a hold-out): a curve of the mean of the three channels. A colored pixel keeps its hue and chroma and is scaled by the gain of that mean; a lift stops at white (error 0.8–2.7 against an effect of 7–12 when darkening, about 40 % of the effect for strong lifts of Highlights and Whites, where PhotoLab also compresses saturated colors). Between the measured amounts the change is interpolated linearly; Blacks −50 stays much more in the darks than half of −100 does. The sliders act one after another, not added up: composed as Shadows, Blacks, Midtones, Whites, Highlights they predict the S-curve with a grey error of 1.6 against an effect of 8.0 (2.2 when added). Blacks +100 lifts a grey of 0.005 to 0.047, but pure black (0) stays black.
- **Contrast** (Light palette; measured at +100, +50 and −50): a mild, symmetric S around middle grey, applied to each channel by the same curve (error 0.6 against an effect of 2.3 at +50). It acts after Selective Tone in the preview. The Tone Curve, Microcontrast and Fine Contrast are not modeled.
- **HSL Saturation** scales the OKLab chroma by `1 + value × membership` (the export clips to sRGB, so a strong positive value saturates less than the formula says). **HSL Luminance** moves OKLab lightness toward white (or black) by a share of the headroom that grows with the chroma, so a pale color hardly moves; this one is only a rough fit (see below).
- **Accuracy** (mean error over the chart, OKLab distance × 100, next to the mean size of the effect): shadows 0.1 (1.9), midtones 0.1 (2.5), highlights 0.03 (1.4), three ranges at six unseen hues 0.3–0.7 (3–5), a hold-out with hues and saturations that were not used in the fit 0.4 (2.4), HSL turns 0.9 (4.3, worst patch 6.6). Luminance of the wheels 0.01–0.09 (2–8), Balance ±59 0.1–0.2 (1–3), Master tint 0.2–1.8 at the twelve measured hues (effect 6–11, saturated patches the least exact), 1.0 (6.1) and 2.2 (10.9) at two hues that were measured only afterwards and not in the table at the time (58° and 130°), HSL Saturation 1.5 (7.1), **HSL Luminance 3.7 (10.9, worst patch 13)**: one alternating experiment each, with no hold-out, so these two are less certain. The directions `n` were measured at ten hues and are interpolated between them. Selective Tone (Blacks, Shadows): 0.7–1.9 against 4–9 for lifts, 2.4–3.5 against 16–20 for a crush (−100: pixels clip). Not measured: Uniformity of the HSL channels, Vibrancy, Luminance with a negative Balance, the Tone Curve and the local contrast sliders.
- To redo it for another PhotoLab version: open `chart.jpg`, make the same gradings, export the 16-bit TIFFs, `analyze dump` them, run `fit14.py` and `emit_tables.py` (Hue and Saturation of the ranges) and `emit_extra.py` (the rest), and rerun `score.sh`.

To enter the suggestions by hand instead of loading the preset, see [section 5b of the tutorial](docs/TUTORIAL.md) (Color Grading palette, and the HSL palette for single colors).

HSL adjustments are not written, for two reasons. (1) PhotoLab has no HSL preset: its presets exist for Color Grading, tone curves, film scans and watermarks, and the general presets (`~/Library/DxO PhotoLab v10/Presets`) are complete snapshots of all settings, so an HSL-only file would be a guess about what PhotoLab accepts. (2) What is known about HSL values, from a sidecar with active HSL (`Overrides` of the `.dop`: `HSLActive = true` and `HSLHueSlices` with *Hue*, *Saturation*, *Luminance* and *Uniformity* per channel, untouched channels at 0) checked against PhotoLab 10's HSL palette on the same photo: *Saturation*, *Luminance* and *Uniformity* are the values of the palette's number fields (shown rounded: −25.56 is −26), −100 to +100 (Uniformity 0 to 100). *Hue* is not a number field: it is the position of the channel's range on the outer ring of the wheel, stored as an offset in degrees from the channel's own center (Red +18.66, Green +11.05 in the sample), and a positive offset turns the range **counter-clockwise** — toward higher DxO hue: red → orange → yellow → green → cyan → blue → purple → magenta. The list in ColorAnalyze keeps to channel, direction and size in sRGB degrees; converting them to the ring's DxO degrees is possible (the piecewise map of `DxOHue`) but not built.

## White balance check

Grading comes after white balance: a color cast shifts every color, so a harmony or a grade built on it aims at the wrong hues. The *White balance* row of the *Prepare* tab (marked ⚠︎ then) says *Slightly cool* or *Clearly warm* when the greys of the photo lean to a color, and explains it when unfolded: *Slight cool (blue) cast in the grey areas (22 % of the photo). Should they be grey? Try a warmer Temperature.* The advice is the opposite of the cast, in PhotoLab's terms (Temperature, Tint). *Slight* starts at a mean chroma of 0.010, *clear* (red icon) at 0.020. It is a hint, not a verdict: a white wall at sunset or a blue-hour sky is colored for a reason, and the check cannot tell. It looks at the whole photo (no subject weighting).

**How the grey is found.** Under one light every grey thing, dark or light, has the same ratio between red, green and blue. The check looks for the ratio that most pixels share (within about 6 %, OKLab lightness 0.25–0.92), prefers one that runs from dark to light over one flat area, and one close to neutral over one further off, up to a chroma of 0.045: beyond that a colored wall is more likely than a cast. Fewer than 3 % of the photo with one grey gives no judgment: *No grey found*. Averaging everything of low chroma, as earlier versions did, called a photo with a cast of 1300 K neutral, because faded blues balanced the tinted greys. A large area in one pale color can still pass for grey.

The JSON export carries `whiteBalance` (`verdict`, `cast`, `neutralSharePercent`, `direction`, `advice`) when the photo could be judged.

### Trying out another white balance

Step 1 has two sliders, **Temperature** (right is warmer) and **Tint** (right is toward magenta), and **Pick Grey**: click it, then click something in the photo that should be grey, and both sliders are set so that it is (also *Analysis ▸ Pick Grey for White Balance*; Esc stops). A spot that is too dark, blown out or too colorful is refused with a reason. The spot is marked with a small eyedropper on the photo. **Reset**, or a double-click on each slider, brings the photo back as it was.

Everything follows: the photo on the left, the colors of the markers (they stay where they are), harmony, checks, pixel scope, grading, variants, the preview, the PNG report and color list, and **Export Graded Photo**. While it is on, the photo says *White balance on: Temperature −12 · Tint +4*, and the photo beside the preview is called *White balance only* instead of *Original*. To find other dominant colors in the corrected photo, use *Re-analyze*. The setting belongs to the photo: it is saved in its session, ⌘Z undoes it, and the next photo starts at 0. The reference photo, a graded version from PhotoLab and the photos of a series are not changed by it.

**Set it in PhotoLab too.** A Color Grading preset cannot carry a white balance, and the suggested values are for the corrected photo. So the *PhotoLab* tab then starts with *Set the white balance first*: click PhotoLab's White Balance eyedropper on the same grey spot, before the grading.

**The steps are no PhotoLab values.** They count from the photo as it is, without Kelvin values. PhotoLab sets White Balance on the RAW data, before its camera profile; ColorAnalyze can only scale the red and blue of the finished pixels. How much a step scales them follows what PhotoLab's own sliders did to the grey of one RAW ([`calibration/whitebalance`](calibration/whitebalance/README.md)): a step of Temperature is about 1.5 mired (50 K around 5700 K), a step of Tint about one of PhotoLab's. The two match by eye, not by number, least of all for a RAW. An earlier version suggested Kelvin values and applied them by itself; on a warm interior its preview came out much cooler than PhotoLab, so now nothing is corrected until you do it. For the closest result set the white balance in PhotoLab, export, and analyze that export.

The JSON export carries `whiteBalanceAdjustment` (`temperature`, `tint`) when it is not 0; the colors in it are then the corrected ones.

## The three tabs

The tabs follow the order of the work. A part that can be judged is one row with a verdict: a green check, or an orange or red warning. Click the row to unfold the numbers, the explanation and the finer settings; which rows are open is remembered. A new photo starts on *Prepare*.

**Prepare** – is the photo ready for color?

- **White balance**: *Good*, *Slightly warm*, *Clearly cool* and so on, or *No grey found* (see above). The Temperature and Tint sliders and the eyedropper try out a correction.
- **Tone**: *Good*, or the most serious finding: *Highlights blown*, *One color clipped*, *Shadows crushed*, *No real black*, *No real white* or *Flat*. A grade cannot bring back what is clipped, and a photo without a real black or white looks flat whatever its colors do. The check is measured on every other pixel of the photo and reports:
  - **Blown highlights**: all three channels at white, from 0.5 % (clear from 3 %).
  - **A clipped channel**: one channel at white where the others are not, i.e. a saturated color that has lost its gradation, from 1 % (clear from 5 %).
  - **Crushed shadows**: all three at black, from 2 % (clear from 8 %).
  - **No deep black**: the darkest 0.5 % above lightness 25 (clear above 35).
  - **No bright white**: the lightest 0.5 % below 80 (clear below 70).
  - **Narrow range**: under 50 between them.

  Each finding comes with what to try in PhotoLab, e.g. *Lower Highlights or Whites (Light palette), or recover them from the RAW*. When the *Intention* asks for soft tones (*zacht*, *mist*, *nostalgisch*: light–dark low), a missing black or white is no fault and is not reported. With a graded version or the preview on, a line shows what the grade does, e.g. *Predicted: black 19 → 12 · white 87 → 95 · blown 0.0 % → 1.2 %*; it turns red when the grade clips more. The JSON export carries `tone`.
- **Subject**: the separation of subject and background.

**Look** – what should it become?

- **Intention**, **Harmony** (every harmony with how well it fits, the best first: *very good* under 5° from the colors, *good* under 10°, *fair* under 25°, else *poor*; drag the ◆ on the wheel to rotate it), **Style** and **Amount**.
- **Contrasts**: Itten's contrasts, and the optional steering toward your intention.
- **Reference**: a reference photo or the palette of the series, and how well this photo fits it.
- **Fine-tune**: *Aim at*, the *Sector* around each target, *Protect skin tones*, and the exact numbers of the harmony.
- **Preview**: only there when the preview is less exact for this suggestion, with the reason.

**PhotoLab** – what do you set there? Only what there is to set, in PhotoLab's own values. The help tags (rest the pointer on a line) tell why a range stays as it is and which colors an HSL channel is for. *Local adjustments* folds open when a color cannot get to its target with the photo-wide grading.

In the *Large Wheel* layout the *Amount* slider stays under the wheel.

## Harmony sectors

Color harmony is a *sector* on the wheel, not a line (Matsuda's templates, Cohen-Or's *Color Harmonization*): a color a few degrees off the ideal hue still looks harmonious. The **Sector** slider (*Look* tab, *Fine-tune*) sets the half-width of the sector around each target, 0° (exact hue) to ±30°, default ±10° (remembered); the detected harmony, preview and markers follow while you drag. The wheel shows the sectors as faint wedges around the dashed spokes. A color inside a sector is **on target**: its harmony shift is 0, it adds nothing to the fit deviation, and the Color Grading and HSL suggestions leave it alone; a color outside is moved to the *near edge* of the sector, not to its middle, so the suggestions are smaller than with *Exact hue*. *fit ±X°* is the weighted distance of the colors to their sectors, and the detected template may be a simpler one than before. The sector width is not part of the saved session, but it is named wherever the harmony is: *· sector ±10°* (or *· exact hue*) after the target hues in the window and in the PNG report, and `sectorDegrees` under `harmony` in the JSON export. Command line: `--harmony-sector exact|narrow|wide|0-30`.

## Contrasts (Itten)

A harmony template only says how the hues are ordered on the wheel. How a photo looks depends at least as much on how light it is against dark, warm against cool, vivid against muted, and large against small. The *Look* tab has a row **Contrasts**: Johannes Itten's contrasts, measured on all pixels of the photo in OKLab, each as a bar from 0 to 100 with a short reading. None is better high or low; they describe the photo, and what suits it depends on what it should feel like (the *Intention*).

- **Light–dark**: the tonal range from the 5th to the 95th percentile of lightness (*range 21–77*). The *low key* / *high key* label comes from the mean lightness.
- **Warm–cool**: how evenly the color is split between warm hues (magenta-red to yellow) and cool ones, weighted by chroma (*warm 54 % · cool 46 %*). It is scaled down when little of the photo has color.
- **Saturation**: how saturated the colors are, from the median and the 97th percentile of chroma together (*moderate overall, peaks at 11*). It measures a level, because that is what moods such as *calm* or *vivid* ask about. Itten's contrast of saturation (vivid against muted) shows in the gap between the two numbers in the reading, and in *Extension*.
- **Hue**: how many hue families there are and how evenly spread (*orange, blue, cyan*), from the chroma-weighted spread of hue over twelve families of 30°.
- **Complementary**: how much of the color sits in families 150°–180° apart (*orange against blue*).
- **Extension** (Itten's contrast of quantity): a small area of strong color against a large one (*orange on 5 % of the photo, 2.1× as saturated*). The patch must cover 0.3–12 % of the photo.
- **Hue order**: the fit of the harmony template, as one signal among the others (100 on target, 0 at ±30° or more).

**From the intention.** Mood words in the *Intention* (English and Dutch, matched on the beginning of the word) say which way contrasts should go. Each asked contrast gets an arrow in the *Contrasts* row, **↑** for high and **↓** for low. The arrow is green when the photo is there (60 and up for high, 35 and below for low), orange half way, and red the other way. Folded, the row says *As intended* or *Not yet as intended*.

- *calm/rustig*: hue, saturation, complementary and light–dark low.
- *soft/zacht/mist*: light–dark and saturation low.
- *dramatic/dramatisch*: light–dark and extension high, hue low.
- *moody/somber*: light–dark high, saturation low.
- *energetic/levendig/kleurrijk*: saturation and hue high.
- *cinematic/filmisch*: warm–cool and complementary high.
- *nostalgic/vintage/faded*: saturation and light–dark low.
- *fresh/fris*: warm–cool low.
- *minimal/eenvoudig/monochroom*: hue low.

A contrast that one word wants high and another low gets no arrow. Temperature words (*warm*, *koel*) are left to the style.

**Steer toward your intention** is an optional checkbox in the *Contrasts* row of the *Look* tab (off by default, remembered). When it is on, the app tries every style with four levels of HSL Saturation (none, ±10, ±20, ±30) and keeps the combination whose predicted contrasts come closest to the intention, with the least change. It looks for that combination at amount 1, so moving the *Amount* slider does not change the choice; the chosen HSL Saturation and Light palette then follow the slider like the rest of the grading, and at 0 nothing is left of them. The predicted strengths stay those at amount 1, and the tab says so.

- **How it judges.** The prediction is the calibrated model of PhotoLab applied to about 4,000 pixels. A style that costs hue accuracy, any saturation change and any style at all count slightly against a combination, so a photo that already meets the intention stays *Neutral*.
- **How the HSL Saturation is chosen.** It goes down on all channels for a low saturation, up for a high one, down on all channels but the accent's for a strong extension, and down on the accent's channel for a weak one. Channels with protected colors (skin, colors locked by hand) are left alone.
- **What changes in the app.** The style picker is disabled and shows the chosen style. The tab says what was chosen and the predicted strengths, e.g. *Chosen for your intention: style Warm overall · HSL Saturation Blue −30, Red −30* and *Predicted: Hue 79 → 19 · Complementary 78 → 15 · …*. The suggestion, the preview, the predicted contrasts, the Color Grading preset and the *PhotoLab* tab follow. The tab gets a section *HSL: Saturation per channel*, to set by hand, since a preset cannot carry HSL.
- **What it can move.**
  - Warm–cool and complementary, through the styles' casts.
  - Saturation and extension, through HSL Saturation.
  - Hue, through casts and saturation.
  - Light–dark, through the Light palette. When light–dark is asked for, it also tries S-curves of Selective Tone: Blacks −40, Shadows −20, Highlights +30 and Whites +20, times 0.5, 1 and 1.5, as measured in `calibration/exports/T-scurve`. It also tries Contrast +30 and +60, the reverse S-curve, and Contrast −40.

  On the sample photo, *dramatisch* gets an S-curve (Blacks −60, Shadows −30, Highlights +45, Whites +30): light–dark goes from 65 to 100 and extension from 41 to 88. *Zacht, nevel* gets the reverse: light–dark from 65 to 36. The *PhotoLab* tab lists the result under **Light palette** (Selective Tone and Contrast, set by hand). The Light palette is calibrated less closely than Color Grading, so check the result in PhotoLab.
- **What it cannot move.** Whatever goes beyond these levers. A contrast it cannot reach is named in orange; for light–dark the advice is a stronger Tone Curve in PhotoLab.
- **Variants.** Pinning a variant keeps the chosen style but not the HSL Saturation.
- **Command line.** `--steer-intention on|off` (with `--intention`). The JSON export carries `steering` (style, `hslSaturation`, `lightPalette`, and the strengths before and after). The full list is `Intention.contrastMoods`. With the preview on, the predicted number is green when it moves toward the aim and red when it moves away. [The tutorial](docs/TUTORIAL.md#4b-lees-de-contrasten) explains how to use the contrasts in practice, in Dutch.

With a graded version or the preview on, each row also shows the strength after grading (*42 → 55*, and a tick on the bar), so you see what a grade does to the character of the photo and not only to the hues. Simultaneous contrast, Itten's seventh, is an effect in the eye and not a property of the colors, so it is not measured. The JSON export carries `contrasts` (strength, reading, `after`, and `aim` / `aimStatus` when the intention asks for it). The profile is not in the PNG report.

## Protect a color

Some colors are chosen on purpose and should not be pulled toward the harmony: the yellow jacket, a red boat, skin. **Click the lock in the color's list row, or right-click its marker on the photo ▸ Protect Color (keep its hue)** (click the orange *Protected* label, or *Unprotect Color*, to undo it). Each list row also has a trash button that removes the marker. A protected color is aimed at its own hue instead of at the harmony or reference target, so the *DxO Color Grading* suggestion, the predicted fit and the preview tint the photo around it, and the HSL hue turns skip it. Its list row shows an orange *Protected* label and *Protected* in orange instead of the harmony line. It is saved in the session (⌘S, as `isProtected` on the marker; older sessions still open) and is part of Undo/Redo. **Skin tones protect themselves**: with **Protect Skin Tones** (*Look* tab, *Fine-tune*, or **Analysis ▸ Protect Skin Tones**; on by default, remembered) every color that gets a *Skin tone* row (see *Skin tone line*) is treated as protected, with the row saying *Skin tone, kept as it is*. A choice by hand wins: *Unprotect Color* on such a color keeps it out of the protection, *Protect Color* on any other color adds it; the choice is saved in the session (a color without a choice follows the setting). The skin rule is a hue/saturation rule of thumb, so sand, wood or a red wall may be protected too — unprotect them. Command line: `--protect-skin on|off`. It protects the *hue* only: the other colors may still pull the wheels a little, so check the preview. Command line: `--protect 2,5` (marker numbers, after any `--add-missing`).

## Remembered settings

These choices are remembered between launches and are active when the app starts: the **number of colors**, the **color wheel** (RGB, RYB, DxO, OKLCH, CIELAB, Munsell, Itten), **subject weighting**, the **skin tone line**, the **pixel scope**, the **Color Grading amount** and the **preview** (on or off, and ×1 / ×2 / ×4). Two things take precedence for one run and do not change what is remembered: the saved session of a photo (the number of colors, weighting and wheel it was saved with, saved with ⌘S) and options given on the command line (`--wheel`, `--weighting`, `--grading-amount`). Remembered values are in the app's preferences (`defaults read local.coloranalyze`); `defaults delete local.coloranalyze` returns everything to the defaults.

## Intention

Color grading starts with the feeling you want, not with the harmony. The **Intention** field (at the top of the *Look* tab) is for one or two lines about what the photo should feel like — *late summer, warm and calm* — written before you choose or accept a harmony, so the harmony serves it and not the other way round. **Moods** adds or removes common words (warm, cool, calm, energetic, dramatic, nostalgic, fresh, moody, soft) as comma-separated items; the text is free otherwise.

**Style from the intention.** When the note holds temperature words — English or Dutch, matched on the beginning of the word, so *warm* also finds *warme* and *koel* finds *koele* — the *Look* tab offers the matching style: *Rustige, warme avond* → *Fits “warme”: warm highlights, cool shadows* with a **Use** button (warm: warm, glow/gloed, gold/goud, sunset/zonsondergang, sunny/zonnig, cozy/gezellig, summer/zomer, autumn/herfst, evening/avond; cool: cool/koel, cold/koud, icy/ijzig, winter, fresh/fris, blue/blauw, mist, melancholy). Nothing changes until you click it; *cinematic/filmisch* suggests *Teal & orange* and *faded/vintage/retro/nostalgic* suggests *Faded* when the note has no temperature word; a note with both kinds of words, or none, suggests nothing, and the hint disappears when the style is already chosen or the grading only strengthens tints.

The note belongs to the photo: it is saved in the session (⌘S) and comes back when the photo is opened again, appears in the PNG report under the title (*Intention: “warm, calm, nostalgic”*) and as `intention` in the JSON export. Opening another photo starts with an empty field. The series window has its own field (*Intention for the series*), saved in the series file, the series JSON and the overview image. Command line: `--intention "warm, calm"` (applies to the photo and the series; combine it with the export options).

## Color wheels (RGB, RYB, DxO, OKLCH, CIELAB, Munsell, Itten)

The wheel type (**View ▸ Type** at the wheel, or **Analysis ▸ Color Wheel**: **RGB, RYB, DxO, OKLCH, CIELAB, Munsell, Itten**) changes the wheel the harmony is computed and drawn on. Colors never change, only where a hue sits on the wheel.

- **RGB** is the ordinary sRGB hue circle.
- **RYB** is the traditional artist's red–yellow–blue wheel (Adobe Color's "artistic" wheel; most color-theory teaching, including the classic complements red–green, orange–blue and yellow–violet, is based on it): a piecewise-linear map through the 12-step artist's wheel (sRGB hue → RYB position: red 0→0°, orange 30→60°, yellow 60→120°, green 120→180°, cyan 180→210°, blue 240→240°, violet 270→300°, magenta 300→330°).
- **DxO** is PhotoLab's own hue axis (the HSV hue in Rec.2020 that its Color Grading and HSL wheels use, see *DxO hue axis* above). An angle on this wheel is the **Hue number PhotoLab shows**, and the wheel is oriented like PhotoLab's: 0° at the right, counter-clockwise. A harmony found here is one in PhotoLab's terms (the complement is +180° on PhotoLab's wheel, which in sRGB degrees is not 180°). The map is one point per degree through `DxOHue.fromSRGB`, i.e. a color is placed where the *pure* color of its sRGB hue sits; a pale color is up to about 9° from where PhotoLab measures it. The colors on the disc are the pure colors at each DxO hue.

- **OKLCH** is the hue angle of OKLCH, the polar form of OKLab: a perceptual wheel, where equal steps look like equal steps of color. On the sRGB circle green and yellow are stretched (green covers 60°–180°, blue only 30°), here they are not, so a harmony angle such as *Triadic* or *Split-complementary* means what it says to the eye. Positions come from one point per degree through the OKLab hue of the pure color with that sRGB hue (red 29°, yellow 110°, green 142°, cyan 195°, blue 264°, magenta 328°); a color is placed where the pure color of its sRGB hue sits, so a very pale or dark color is not corrected for its own chroma and lightness. The disc shows the pure colors at each angle.
- **CIELAB** is the hue angle of the a*/b* plane (D65), the classic perceptual color map: like OKLCH, but with its own, older distortions (blue is stretched toward purple).
- **Munsell** places the 100 Munsell hues 3.6° apart, 5R at 18°, 5Y at 90°, and so on. The sRGB position of each of the 40 hues from 2.5R to 10RP comes from the Munsell renotation, at value 6 and the highest chroma (up to 10) that fits sRGB; in between it is interpolated. Munsell hue lines bend in sRGB with chroma and value, so a color's position is that of the pure color with its sRGB hue.
- **Itten** is the twelve-color wheel of Johannes Itten (30° steps, red at 0°), through the sRGB hues of his printed colors: a warm yellow, a deep blue and a green nearer yellow than sRGB green.

In every wheel but RGB the wheel image, marker positions, harmony detection, target spokes, the rotation handle and the fit are all on that wheel. Everything that is *given to DxO* in the list stays in sRGB hue degrees: hue shifts and target hues in the list, "Target hues (RGB)" and the CSV/JSON columns are converted back to sRGB degrees. (The Hue numbers of the Color Grading suggestion and the HSL box are always PhotoLab's, whatever wheel is shown.) Command line: `--wheel rgb|ryb|dxo|oklch`; the choice is saved in the session, the series file, the report and the JSON export.

## Subject weighting (saliency)

Large calm areas (sky, wall, field) dominate a plain pixel count, while the colors of the subject are small. **Subject** in the toolbar (or **Analysis ▸ Subject Weighting**) lets what a viewer looks at count more: Apple Vision's attention-based saliency gives every pixel a weight from 1 (background) up to 1 + 4 (**Moderate**) or 1 + 12 (**Strong**) on the most salient spot. The weights are used for:

- the clusters themselves (weighted k-means), so subject colors are found even when they cover little area;
- the percentages in the list, the harmony fit and the exports (`coverage_pct` is then the weighted share; `area_pct` keeps the plain pixel share);
- where the markers land (the patch of a color that lies on the subject wins).

**Show Subject Map** (`M`) darkens everything outside the detected subject, so you can see what the weighting is based on. Changing the weighting re-analyzes the photo and resets the markers, like changing the number of colors; weighting is part of the saved session, the PNG report subtitle and the JSON export (`weighting`). Command line: `--weighting off|moderate|strong` (overrides a saved session).

If the subject cannot be detected in a photo, the window says so and that photo's colors count unweighted (in the series window the message lists the photos; in a batch run it goes to stderr). Saliency measures visual attention (contrast, color, position), not "the person" or "the product": a bright background object can pull weight away from the real subject. Check the subject map, and add a marker by hand where the weighting misses.

## Target saturation

Select a color and **Saturation** takes the place of the lightness strip under the wheel (−100 % to +100 %; drag, or use the triangles next to it for steps of 1, which repeat while held; double-click resets). It aims that color at more or less chroma; the lock beside it protects the color. For a grey color, with a graded version loaded or with *Aim at ▸ Tints* there is no target to set, and the lightness strip stays. The goal goes to PhotoLab's HSL Saturation of the color's channel, which scales OKLab chroma by exactly 1 + the value (see the calibration): the share-weighted mean of the colors in the channel that have a goal, following an Amount below 1, and over what the steering chose. A protected color in the channel without a goal of its own leaves the channel alone. Colors more than 10 % off their saturation, also those dragged along in a shared channel, appear under *Local adjustments* with the Saturation still to set. The goal is saved per marker.

## Distinctive colors

The toolbar's picker next to *Colors* (and *Analysis ▸ Find Colors By*, remembered, `--selection area|distinctive` on the command line) chooses what makes a color worth a marker. **Distinctive**, the default, takes the outspoken colors: candidates are pixels of OKLab lightness 0.15–0.97 with chroma of at least half of what the upper quarter of the photo reaches (0.03–0.06), clustered by hue with little regard for lightness. The strongest comes first; each next one must lie at least 20° from those chosen and scores by chroma^1.5 × hue distance (up to 60°) × how coherent its patch is × area^0.25, so a yellow jacket and a large blue water both get a place. When no other hue is left, the same hue counts when it is at least 0.2 lighter or darker; what is still missing comes from the dominant colors. Because the large neutral parts now have no marker, the grading guards greys as the Separation aim does. **Area** ranks by surface, as below. Saved sessions keep how their colors were found; sessions from before this choice count as Area.

## Accents: small, striking colors

The analysis ranks colors by surface area, so a red boat or a yellow jacket often misses out. **Accents** in the toolbar (0–3, remembered, next to *Colors*, only with *Area*) reserves that many of the colors for accents: with 6 colors and 2 accents you get 4 dominant colors and the 2 most striking colors they leave out. An accent marker has a ★ and an *Accent* label in the list.

The candidates are the photo's patches, found apart from the dominant colors: pixels that are saturated (OKLab chroma above 0.06) and not so dark or light that their hue is noise, grouped by hue so that a band of nearby hues and lightnesses (a rusty pipe) stays one patch. A patch counts when it covers at least 0.15 % of the photo, forms a coherent whole (at least 35 % of a window of 6 % of the short side is that color, so grain, glints and chromatic aberration do not qualify) and its color lies further than 0.05 from the colors already chosen. Patches score by chroma² × distance × how well they fill their window; size only has to clear the minimum, so a small vivid patch beats a big, milder one (a sunset glow). A photo without such a color gives the slot back to a dominant color, and the result is then the same as asking for the number of accents it has. With subject weighting on, the subject counts more here too. Saved in the session; `--accents N` on the command line.

## Suggest a marker for a missing color

The analysis follows surface area, so a small subject or accent — a red boat on blue water, a yellow jacket — often gets no marker. **Suggest Marker** (the wand in the *Markers* group of the toolbar, **Analysis ▸ Suggest Marker for a Missing Color**, ⌥⌘M) adds one on the color that no marker represents yet. Every pixel further than 0.08 (OKLab) from all marker colors counts with its squared distance, so a large patch of a slightly different color and a small patch of a very different one can both win; the pixels are clustered and the marker goes on the middle of the best patch of the heaviest cluster (with subject weighting on, patches on the subject win). Press it again for the next color; when nothing noteworthy is left it says so. It can be undone like any marker change. Existing markers are never moved.

On the sample photo of the [tutorial](docs/TUTORIAL.md) the first suggestions after the six automatic markers are the dark shore, the orange glow at the horizon, the yellow jacket and the red hull of the boat. Command line: `--add-missing N` adds N such markers before exporting.

## Undo and redo

**Edit ▸ Undo / Redo** (⌘Z / ⇧⌘Z) takes back and redoes changes to the markers: adding (also with Suggest Marker), removing, dragging (a whole drag is one step, whatever the distance), arrow-key nudging (a burst of keys is one step) and **Re-analyze** — including the re-analysis that follows a change of the number of colors or of the subject weighting — so hand-placed markers are not lost by accident. The white balance is covered too: a drag on a slider, a picked grey and Reset are one step each. The selection comes back with them, and a message under the photo says what was undone (*Undid Move Marker 3*). Up to 200 steps, kept per window; opening another photo starts with an empty history. Not covered: harmony and wheel choices, zoom, the comparison with a graded version, the intention text and the series window.

## Zooming in to place markers

Zoom into the photo to put a marker on exactly the right pixel (1× = whole photo, up to 32×):

- **Zoom**: pinch on the trackpad, ⌘- or ⌥-scroll (zooms around the pointer, so what is under the cursor stays there), the **+ / −** buttons and the zoom menu in the toolbar (Fit Photo, Actual Pixels, 2× 4× 8× 16×), or **View ▸ Zoom In / Zoom Out** (⌘+ / ⌘−).
- **Move**: scroll, or drag the photo itself. The photo cannot be moved out of the pane.
- **Back**: **View ▸ Fit Photo** (⌘0), the *Fit* button in the zoom indicator at the bottom right, or **Actual Pixels** (⌘1: one image pixel per screen point).
- **Markers**: they keep their position on the photo and become slightly smaller while zoomed in. Dragging one moves it in the zoomed photo, so a small step on screen is a small step on the photo; regions, the color list and the wheel update live as before.
- **Arrow keys**: with a marker selected, the arrow keys move it by one pixel of the photo as shown (⇧ = 10 pixels; hold the key to keep moving) — the last step when dragging is too coarse. Keys pressed one after the other on the same marker are one undo step. The keys keep their usual job while you type in a text field or work in another control; clicking or dragging a marker (on the photo or on the wheel) ends text editing, so the arrows work right away. The photo moves along when a nudged marker would leave the pane; choosing a marker in the list or on the wheel, or adding one (Suggest Marker), brings it into view as well while zoomed in.
- **Sample aid**: while zoomed in, the selected marker shows a dashed ring with ticks — the area its color is averaged over — and a dot at the exact spot. Place the dot, not the badge.
- Beyond roughly 1.5 screen points per image pixel the photo is drawn with hard pixels instead of smoothed, so you see what is actually sampled.

Zoom and position are not part of a saved session: a photo always opens at 1×. Before/after (including the split divider), regions and the subject map follow the zoom. Double-click still adds a marker, now at the zoomed position.

## Region overlay

Hover a color in the list, or select (click) a marker on the photo or the wheel, or drag a marker: everything outside that color's region is dimmed and the photo shows "Region of color N · x% of the photo". The region is exactly the set of pixels nearest to that marker color — the same pixels the coverage percentage counts. Toggle with the **Regions** toolbar button (or `G`). Use it to see where a DxO local adjustment or control point should go.

## Before / after comparison

Export the graded version from DxO (same framing, e.g. JPEG/TIFF) and load it with **Compare** (⇧⌘O). The graded photo is sampled at the same marker positions, so you see what your grading actually did:

- **Photo**: Before / Split / After (segmented control in the toolbar, `\` toggles before/after). Drag the divider in Split mode. A warning appears when the aspect ratio differs, because marker positions then no longer line up.
- **Wheel**: dashed ghost badges and arrows show where each color moved; the lightness strip gets a ghost per color too. *Distance* under *Look ▸ Fine-tune* shows the harmony fit before → after.
- **List**: per color the after hex, Δhue / Δsat / ΔL*, and whether the hue shift to the harmony target got smaller (green) or larger (red).

Markers can still be dragged while comparing; the after colors follow.

`ColorAnalyze photo.jpg --graded graded.jpg` opens both directly.

## Saving a session

**File ▸ Save Session** (⌘S) writes `photo.ext.coloranalyze.json` next to the photo: marker positions, number of colors, harmony choice and rotation, the grading choices (style, amount, aim, skin protection, width of the targets, steering by the intention), the white balance set by hand, and the graded version with the comparison view. Opening the photo again restores all of that automatically (colors are re-sampled from the photo). The grading choices of a session are for its own photo: the next photo gets back what you had before, unless you changed it since. Sessions of before these choices were saved leave them as they are. The title shows "— Edited" while there are changes that are not saved. **Re-analyze** replaces the markers; the file on disk only changes when you save again. The sidecar is plain JSON, so it can be kept, copied or edited with the photo.

## PNG report

**File ▸ Export Report as PNG…** (⇧⌘E) renders the window as one image (3616 px wide): photo with markers (before and after when a graded version is loaded), color wheel with harmony targets and shift arrows, lightness strip, and the full color list with hex / RGB / HSL, coverage, DxO channel, tonal range, harmony shift and the before → after deltas.

For batch use: `ColorAnalyze photo.jpg [--graded graded.jpg] --export-report report.png` writes the report and quits. A saved session next to the photo is used if present.

## Color list export (CSV / JSON)

**File ▸ Export Color List as CSV…** (⌥⌘E), **… as CSV for Excel (;)…** (⌃⌘E) or **… as JSON…** (⌥⇧⌘E), or the **Export** menu in the toolbar. One record per color with: hex, RGB, HSL (hue in degrees, saturation and lightness in %), CIE L*, coverage %, marker position (x, y; 0–1, top-left origin), DxO HSL channel, tonal range, nearest harmony target hue and the hue shift needed to reach it. With a graded version loaded each color also gets the after hex/RGB, Δ hue / saturation / lightness / L*, and the remaining harmony shift.

- **CSV**: header row, comma separator, `.` as decimal separator, CRLF line ends; the `after_*` columns only appear when a graded version is loaded.
- **CSV for Excel (;)**: the same table with `;` as separator and `,` as decimal separator, which is what Excel expects with a Dutch locale — double-click it and the columns and numbers come out right. On a machine with an English locale use the plain CSV instead. The file is ASCII, so no byte-order mark is needed.
- **JSON**: the same records under `colors`, plus `photo`, `graded`, `exportedAt` and a `harmony` object (kind, auto-detected, rotation, target hues, fit before and after).

Batch use: `ColorAnalyze photo.jpg --export-colors list.csv --export-colors list.json --export-colors-excel list-nl.csv` (for `--export-colors` the extension picks CSV or JSON; the options can be repeated and combined with `--export-report` and `--graded`).

## Palette export (swatches and image)

The colors can also leave the app as a palette: **File ▸ Export Color Palette as Swatches (.ase)…** or the *Export* menu of the toolbar.

- **Swatches (.ase)**: an Adobe Swatch Exchange file with one group (*photo – ColorAnalyze*) and a swatch per color, named *1 – #253C54*. Photoshop, Illustrator, InDesign, Affinity and other tools read it into their swatch panels. The colors are sRGB; a color outside the sRGB gamut (wide-gamut photo) is clamped. Checked against an independent parser, not yet in each of those programs.
- **PNG**: **Export Color Palette as PNG…** writes one image (3200 px wide) with a bar in which each color is as wide as its share of the photo, and below it a card per color with number, hex and share — for a moodboard or to hand over.

Command line: `ColorAnalyze photo.jpg --export-colors palette.ase --export-colors palette.png` (the extension picks the format: `.ase`, `.png`, `.json`, otherwise CSV).

The series window has the same for its shared palette: **Shared Palette as Swatches (.ase)…** in its *Export* menu, or `--export-series palette.ase`; the group is named *series name – ColorAnalyze*.

## Toolbars

Both windows group their buttons by purpose, with a gap between the groups (the system's toolbar spacer on macOS 26 and later):

- **Main window**: *File* (Open, Save Session, Export) · *Analysis* (number of colors, Re-analyze, Subject weighting and map) · *View* (Zoom Out / zoom menu / Zoom In, Regions, Compare with the Before/Split/After switch and Close) · *Markers* (Add, Remove) · *Series*.
- **Series window**: *Photos* (Add, Remove) · *Analysis* (colors per photo, palette size, Subject weighting) · *View* (Sort by Score) · *Export*.

Every button has a tooltip with its keyboard shortcut where there is one.

## Build & run (no Xcode needed)

```bash
./scripts/build-app.sh          # → build/ColorAnalyze.app
open build/ColorAnalyze.app
./scripts/test.sh               # unit tests (Swift Testing)
```

`ColorAnalyze.app/Contents/MacOS/ColorAnalyze /path/to/photo.jpg` opens a photo directly. Runs with an export option (batch) ignore the remembered window settings and start from the defaults (6 colors, no accents, RGB wheel, sector ±10°, no weighting, neutral style, amount 1); use `--colors N`, `--accents 0-3`, `--protect-skin on|off`, `--harmony-sector exact|narrow|wide|0-30`, `--weighting`, `--wheel`, `--grading-style`, `--grading-amount` to change them. A wrong option value, an unknown option or a missing file stops with exit code 2, a failed export with exit code 1. JPEG, PNG, TIFF, HEIC and camera RAW (via macOS's RAW decoder) are supported.

## How the analysis works

1. Photo is decoded with EXIF orientation and converted to sRGB; a 256 px copy is used for clustering, a 1024 px copy for sampling.
2. k-means++ in OKLab with 2× the requested count, run 5 times from fixed seeds with the tightest result (lowest summed squared distance) kept, so a poor start cannot merge two small accents, near-duplicates (ΔE_OK < 0.05) merged, largest *n* kept.
3. Each marker goes to the center of the largest homogeneous patch of its cluster; its color is the average in a small disc there.
4. Coverage = share of pixels nearest to each marker color (recomputed live while dragging).
5. Harmony = template and rotation with the lowest weighted hue error; weights = coverage × chroma, neutrals ignored. Templates (offsets from the first target): monochromatic [0], analogous [−30, 0, 30], **analogous + accent** [−30, 0, 30, 180] (neighbours with the complement as an accent), complementary [0, 180], split-complementary [0, 150, 210], triadic [0, 120, 240], **tetradic / rectangle** [0, 60, 180, 240] (two complementary pairs, for photos with two color families and their counter-colors) and square [0, 90, 180, 270]. Each extra target costs 50 degrees² in the comparison, so a simpler template wins when the fit is similar.

DxO channel centers (Red 0°, Orange 30°, Yellow 60°, Green 120°, Cyan 180°, Blue 240°, Purple 270°, Magenta 300°) and the L* 33/66 tonal split are approximations of DxO's own working space.

## App icon

`Resources/AppIcon.icns` is bundled by `build-app.sh`. It is drawn in code (`scripts/make-icon.swift`: dark tile, color wheel, harmony spokes, four markers); to change the design edit that file and run `./scripts/make-icon.sh`, which regenerates the `.icns` with `iconutil` (no Xcode needed).

Note: SwiftUI's `@State` is a macro the Command Line Tools cannot expand, so view state lives in `AnalysisModel`.
