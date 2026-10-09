test_that("command_starts() keeps multi-line commands together", {
  skip_if_no_zsh()
  code <- c(
    "A=1   # a comment with an unmatched \"quote", #  1 new
    "cat <<EOF",                                    #  2 new
    "heredoc body; if",                             #  3
    "EOF",                                          #  4
    "echo a \\",                                    #  5 new
    "  b",                                          #  6
    "if true; then",                                #  7 new
    "  echo y",                                     #  8
    "fi",                                           #  9
    "true &&",                                      # 10 new
    "  echo z",                                     # 11
    "ls |",                                         # 12 new
    "  wc -l",                                      # 13
    "echo \"two",                                   # 14 new
    "lines\"",                                      # 15
    "echo !bang $(( 1 << 2 ))"                      # 16 new
  )
  expect_equal(
    conch:::command_starts(code),
    list(starts = c(1L, 2L, 5L, 7L, 10L, 12L, 14L, 16L), complete = TRUE)
  )
  expect_false(conch:::command_starts(c("echo ok", "cat <<EOF", "no end"))$complete)
})

test_that("command_starts() parses without running anything", {
  skip_if_no_zsh()
  canary <- withr::local_tempfile()
  conch:::command_starts(c("echo hi", paste("touch", shQuote(canary))))
  expect_false(file.exists(canary))
})
