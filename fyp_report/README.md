# FYP reports (LaTeX)

Two reports share the same files:

| Report | Main file | Contents |
|---|---|---|
| 7th semester | `main_7th_semester.tex` | Front matter + Chapter 1 (Introduction) + Chapter 2 (Literature Review) + References |
| 8th semester (final) | `main_final_8th_semester.tex` | Front matter + Chapters 1-7 + References + Appendices |

## 1. Add your details
Edit **only** `personal_details.tex` (university, names, registration numbers, supervisor, session, date).
Also write your own text in `frontmatter.tex` -> *Acknowledgements*, and replace the university-logo box on the title page.

## 2. Build
Easiest: zip this `fyp_report` folder, upload it to https://www.overleaf.com (New Project -> Upload Project), choose the
main file (`main_7th_semester.tex` or `main_final_8th_semester.tex`) as *Main document* and press Recompile.

Locally (TeX Live or MiKTeX installed):

    pdflatex main_final_8th_semester
    bibtex   main_final_8th_semester
    pdflatex main_final_8th_semester
    pdflatex main_final_8th_semester

Run it the same way for `main_7th_semester`.

## 3. Things to finish before submitting
- Replace the grey screenshot boxes (`\shotbox{...}`) with real phone screenshots:
  `\includegraphics[height=7cm]{screenshots/home.png}` (create a `screenshots` folder).
- Chapter 6: run the manual test cases on your phone and fill the **Result** column.
- Check your university's FYP template (margins, fonts, cover page, chapter names) and adjust `preamble.tex` if needed.
- References: add the access date to the web references if your university requires it.
- Update the project-size numbers in Chapter 5 and the Abstract if the code changes.

