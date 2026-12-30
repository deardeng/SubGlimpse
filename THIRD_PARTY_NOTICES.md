# Third-party notices

SubGlimpse's MIT license does not cover the following components.

## Tesseract language data — Apache-2.0

The following files in `Resources/tessdata/` are unmodified copies from
[tesseract-ocr/tessdata_fast](https://github.com/tesseract-ocr/tessdata_fast).
The app includes them under `Contents/Resources/tessdata/`, alongside the
[original license](Resources/tessdata/LICENSE).

| File | Upstream Git blob |
| --- | --- |
| English (`eng.traineddata`) | [bbef4675053b5b468cdb477053e28b1c698ba08e](https://api.github.com/repos/tesseract-ocr/tessdata_fast/git/blobs/bbef4675053b5b468cdb477053e28b1c698ba08e) |
| Simplified Chinese (`chi_sim.traineddata`) | [388bac276d033d06e5ed5ba7a7ad14ae58f97dab](https://api.github.com/repos/tesseract-ocr/tessdata_fast/git/blobs/388bac276d033d06e5ed5ba7a7ad14ae58f97dab) |

## Tesseract OCR — Apache-2.0

SubGlimpse uses the C API of [Tesseract](https://github.com/tesseract-ocr/tesseract)
([license](https://github.com/tesseract-ocr/tesseract/blob/main/LICENSE)).
The build dynamically links the local installation. It does not redistribute
the engine, Homebrew or their transitive libraries.
