# ==============================================================================
# endorser_key() and key_surname()
#
# endorser_key(): reduce an endorser name to a matching key, so that spellings
# of one name compare equal. Used by scripts/lookups/make_endorser_names.R.
#
#   x          character vector of endorser names as written in a source
#   nicknames  data/lookups/crosswalks/nicknames.csv (columns nickname, first_name)
#
# Steps, in order:
#   1. accents to plain letters ("José" -> "Jose")
#   2. remove abbreviations in capitals inside parentheses: "(AFSCME)",
#      "(MO)". Other parentheses are kept as words: "(Local 1)" -> "local 1",
#      so a local is not matched to its national union.
#   3. remove nicknames in quotes: 'Eligio "Kika" de la Garza'
#   4. lower case; "&" -> "and"; other punctuation -> space
#   5. remove a leading "the"
#   6. remove single letters (initials): "James A Leach" -> "james leach",
#      "S.I. Hayakawa" -> "hayakawa"
#   7. first word through the nickname table: "jim leach" -> "james leach"
#
# Suffixes (jr, sr, ii, iii, iv) are kept, so father and son stay apart.
# Returns NA when nothing is left.
#
# key_surname(): the last word of a key, ignoring suffixes
#   ("harold ford jr" -> "ford").
# ==============================================================================

endorser_key <- function(x, nicknames) {
  k <- stringi::stri_trans_general(x, "Latin-ASCII")
  k <- stringr::str_remove_all(k, "\\([A-Z&.-]+\\)")
  k <- stringr::str_remove_all(k, '"[^"]*"')
  k <- stringr::str_to_lower(k)
  k <- stringr::str_replace_all(k, "&", " and ")
  k <- stringr::str_replace_all(k, "[^a-z0-9 ]", " ")
  k <- stringr::str_squish(k)
  k <- stringr::str_remove(k, "^the ")
  k <- stringr::str_squish(stringr::str_remove_all(k, "\\b[a-z]\\b"))
  
  first <- stringr::word(k, 1)
  rest  <- stringr::str_remove(k, "^\\S+")
  full  <- nicknames$first_name[match(first, nicknames$nickname)]
  k <- ifelse(is.na(full), k, paste0(full, rest))
  ifelse(k == "", NA_character_, k)
}

key_surname <- function(k) {
  suffixes <- c("jr", "sr", "ii", "iii", "iv")
  vapply(stringr::str_split(k, " "), \(w) {
    w <- w[!is.na(w) & !w %in% suffixes]
    if (length(w) == 0) NA_character_ else w[length(w)]
  }, character(1))
}

# ---- Test (run by hand after any change) ------------------------------------
# nk <- data.frame(nickname = c("jim", "bob"), first_name = c("james", "robert"))
# endorser_key(c("Jim Leach", "James A Leach", "S.I. Hayakawa",
#                'Eligio "Kika" de la Garza', "José Serrano",
#                "American Federation of Teachers (AFT)",
#                "International Union of Bricklayers and Allied Craftworkers (Local 1)",
#                "The Denver Post", "AFSCME, District Council 37",
#                "Bob Casey Jr.", "", NA), nk)
# Expected:
#   "james leach" "james leach" "hayakawa" "eligio de la garza" "jose serrano"
#   "american federation of teachers"
#   "international union of bricklayers and allied craftworkers local 1"
#   "denver post" "afscme district council 37" "robert casey jr" NA NA
# key_surname(c("harold ford jr", "james leach", NA))  # "ford" "leach" NA