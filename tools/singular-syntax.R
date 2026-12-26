# Makes inst/syntax/singular.xml, conch's grammar for Singular, from the template
# tools/singular.xml.in, with the commands of the Singular that's installed. Their
# names and what they are come from the table its interpreter is built with, and
# the names of the procedures that are always there from its standard library.
# Run it from the package's root after a new Singular comes out:
#
#   Rscript tools/singular-syntax.R

pkgload::load_all(quiet = TRUE)

root <- dirname(dirname(normalizePath(shell_path("singular"))))
table <- readLines(file.path(root, "include/singular/Singular/table.h"))
rx <- '^ *\\{ *"([A-Za-z_]+)" *, *([012]) *, *([^,]+?) *, *([A-Z0-9_]+) *\\},.*'
rows <- grep(rx, table, value = TRUE, perl = TRUE)
part <- function(k) sub(rx, paste0("\\", k), rows, perl = TRUE)
commands <- data.frame(name = part(1), alias = part(2), class = part(4))

# Leave out second names for a command, those of no use outside of Singular, and
# the ones that this Singular was built without.
ask <- function(code) singular_run(code, intern = TRUE)
known <- function(name) ask(sprintf('reservedName("%s");', name)) != "0"
commands <- subset(commands, alias == "0" & !name %in% c("forif", "whileif", "RETURN"))
commands <- commands[vapply(commands$name, known, NA), ]

is_type <- grepl("_DECL(_LIST)?$|^(RING|MATRIX|SMATRIX|INTMAT|BIGINTMAT)_CMD$", commands$class)
is_function <- grepl("^CMD_|^(APPLY|EVAL|QUOTE|LISTVAR_CMD)$", commands$class)
is_variable <- commands$class == "SYSVAR" & commands$name != "LIB"
procs <- ask("listvar(proc);")
procs <- sub("^// (\\S+) .*", "\\1", grep("proc from standard.lib", procs, value = TRUE))

items <- function(names) {
  paste0("<item>", sort(unique(names), method = "radix"), "</item>", collapse = "\n      ")
}
parts <- list(
  KEYWORDS = items(commands$name[!is_type & !is_function & !is_variable & commands$name != "newline"]),
  TYPES = items(commands$name[is_type]),
  FUNCTIONS = items(c(commands$name[is_function], procs)),
  VARIABLES = items(c(commands$name[is_variable], "basering", "newline")),
  # (44105 is 4.4.1p5)
  VERSION = sub("^(.)(.)(.)0?(.+)$", "\\1.\\2.\\3p\\4", ask('system("version");'))
)
xml <- readLines("tools/singular.xml.in")
for (name in names(parts)) xml <- sub(paste0("@", name, "@"), parts[[name]], xml, fixed = TRUE)
writeLines(xml, "inst/syntax/singular.xml")
