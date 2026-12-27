# conch: Persistent Sessions for Non-R Chunks in 'knitr' and 'Quarto'

'knitr' language engines that run the 'zsh', 'bash' and 'fish' chunks of
an R Markdown or 'Quarto' document in long-lived shell processes, so
variables, functions, aliases, options and the working directory carry
over from chunk to chunk. R code can also read and set the shells'
variables, and a 'zsh' or 'bash' can run on another computer or in a
container. A 'mathematica' engine does the same for Wolfram Language
code, in a long-lived Wolfram kernel, and turns its graphics into
figures. A 'macaulay2' engine does the same for 'Macaulay2' code,
showing each result as 'Macaulay2' does at its prompt, and a 'singular'
engine for 'Singular' code. A 'matlab' engine does the same for 'MATLAB'
code, in a long-lived 'MATLAB' process, and turns its figures into the
document's figures, and an 'octave' engine for 'GNU Octave'. A 'lean'
engine does the same for 'Lean' 4 code, with a 'Lake' project's
packages, such as 'Mathlib', and can show the goals of a proof. A 'vhs'
engine records a terminal that starts as a copy of a shell session, or
of the document's R, 'Python', 'MATLAB', 'Mathematica' or 'Macaulay2',
as a video or 'GIF', with 'VHS'.

## See also

Useful links:

- <https://www.kahle.io/conch/>

- <https://github.com/dkahle/conch>

- Report bugs at <https://github.com/dkahle/conch/issues>

## Author

**Maintainer**: David Kahle <david_kahle@baylor.edu>

Authors:

- David Kahle <david_kahle@baylor.edu>
