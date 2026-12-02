# Font fixtures (Phase 8 shaping tests, gate H2)

Small subsets of Noto fonts for the Arabic, Devanagari and CJK shaping tests
in `pkg/text` (decision Q8 in `tasks/01-12-26-phase-08-text-and-ui-plan.md`).
The fonts are under the SIL Open Font License 1.1 (`OFL.txt`, copied from
noto-cjk at the commit below; the Noto Arabic and Devanagari fonts carry the
same licence). Each subset keeps only the characters of the test strings,
with all layout features (`--layout-features='*'`), so GSUB/GPOS behaviour
on those strings is the upstream font's.

## Sources (pinned)

| Upstream file | Repository, commit | SHA-256 |
|---|---|---|
| `fonts/NotoSansArabic/hinted/ttf/NotoSansArabic-Regular.ttf` | notofonts/notofonts.github.io `7a35fe3411ec512a8a0ed9f9e7ace74a24ea3444` | `bdff3e5659d67e67def05b33f749683b9376ae819d65d3dd62ac4640b3aaef48` |
| `fonts/NotoSansDevanagari/hinted/ttf/NotoSansDevanagari-Regular.ttf` | notofonts/notofonts.github.io `7a35fe3411ec512a8a0ed9f9e7ace74a24ea3444` | `4e3c66638958c3e2ab5d37f47a8deb89fffeb7be9985c665a519bbc7ba762313` |
| `Sans/SubsetOTF/SC/NotoSansSC-Regular.otf` | notofonts/noto-cjk `f8d157532fbfaeda587e826d4cd5b21a49186f7c` | `faa6c9df652116dde789d351359f3d7e5d2285a2b2a1f04a2d7244df706d5ea9` |

Downloaded from `https://raw.githubusercontent.com/<repository>/<commit>/<path>`.

## Commands (hb-subset 14.6.0, Homebrew HarfBuzz, macOS)

```
hb-subset --text='سلام عليكم' --layout-features='*' -o NotoSansArabic-subset.ttf NotoSansArabic-Regular.ttf
hb-subset --text='नमस्ते क्षत्रिय' --layout-features='*' -o NotoSansDevanagari-subset.ttf NotoSansDevanagari-Regular.ttf
hb-subset --text='你好世界。中文排版' --layout-features='*' -o NotoSansSC-subset.otf NotoSansSC-Regular.otf
```

| Subset | Bytes | SHA-256 |
|---|---|---|
| `NotoSansArabic-subset.ttf` | 13020 | `b6523c3af838a0233fb7f0d17d4a50109be509d3e2293cc6b1117f73ffcc2754` |
| `NotoSansDevanagari-subset.ttf` | 23064 | `16ffe85417a78799b6c1d2b84753ea73062d9834f34c1863ad869a1fb813be49` |
| `NotoSansSC-subset.otf` | 3768 | `b0d6f728c674e50643f184b1cc2faedb9a89a1d8d450475679fa129fc2c26abf` |

## Reference shaping (`hb-shape --cluster-level=1 --no-glyph-names`, HarfBuzz 14.6.0)

Glyph id `=` cluster (code point index) `+` advance in font units, in visual order.

```
NotoSansArabic-subset.ttf 'سلام'        [28=3+484|5=2+379|25=1+220|13=0+784]
NotoSansArabic-subset.ttf 'س' 'ل' 'ا' 'م' (each alone)  10+1209, 22+695, 2+238, 28+484
NotoSansDevanagari-subset.ttf 'क्षत्रिय'  [12=0+717|49=3+259|23=3+552|8=7+580]
NotoSansDevanagari-subset.ttf 'नमस्ते'    [6=0+555|7=1+598|20=2+389|5=4+570|3=5+0]
NotoSansSC-subset.otf '你好世界。'        [4=0+1000|5=1+1000|2=2+1000|9=3+1000|1=4+1000]
```

The tests compare against these with byte clusters (`--utf8-clusters`).
