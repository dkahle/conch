# conch: Persistent Sessions for Non-R Chunks in 'knitr' and 'Quarto'

'knitr' language engines that run the 'zsh', 'bash', 'fish',
'Mathematica', 'Macaulay2', 'Singular', 'GAP', 'Sage', 'MATLAB', 'GNU
Octave', 'Lean' 4, 'Node.js' and 'Ruby' chunks of an R Markdown or
'Quarto' document in long-lived processes, one for each language, so
variables, functions, options and the working directory carry over from
chunk to chunk. Each statement's output follows its code, as in R
chunks, and plots become the document's figures. R code can also read
and set the shells' variables, and a 'zsh' or 'bash' can run on another
computer or in a container. 'Lean' chunks can use a 'Lake' project's
packages, such as 'Mathlib', and show the goals of a proof. A 'vhs'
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
