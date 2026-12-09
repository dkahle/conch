-- Makes inst/syntax/macaulay2.xml, conch's grammar for Macaulay2, from the
-- template tools/macaulay2.xml.in, with the keywords, types, functions and
-- constants of the M2 that runs it. It uses generateGrammar from M2's Style
-- package, which makes M2's grammars for its own editors. Run it from the
-- package's root after a new M2 comes out:
--
--   M2 --script tools/macaulay2-syntax.m2

needsPackage "Style"

items = names -> demark("\n      ", apply(names, name -> "<item>" | name | "</item>"))

generateGrammar("tools/macaulay2.xml.in", "inst/syntax/macaulay2.xml", items)
