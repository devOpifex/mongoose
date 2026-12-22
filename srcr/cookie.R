#' Cookies
#'
#' `parse_cookies()` reads the cookies a [Request] sent in its `Cookie` header;
#' `req@cookies` gives the same.
#' `set_cookie()` adds a `Set-Cookie` header to a [Response]; call it once
#' per cookie.
#'
#' @param x A [Request] (`parse_cookies()`) or a [Response] (`set_cookie()`).
#' @param name `character` cookie name: letters, digits and
#'   ``!#$%&'*+-.^_`|~``.
#' @param value `character` value, percent-encoded (`parse_cookies()`
#'   decodes it).
#' @param ... Passed to methods; for `set_cookie()`, options of the
#'   [Response] method:
#'   \describe{
#'     \item{`max_age`}{Seconds until the cookie expires; `0` deletes it.}
#'     \item{`expires`}{`POSIXct` or `Date` when the cookie expires.}
#'     \item{`path`, `domain`}{`character` scope of the cookie.}
#'     \item{`secure`}{Only send the cookie over HTTPS (default `FALSE`).}
#'     \item{`http_only`}{Hide the cookie from JavaScript (default `FALSE`).}
#'     \item{`same_site`}{One of `"Lax"` (default), `"Strict"` or `"None"`
#'       (requires `secure = TRUE`).}
#'   }
#'
#' @return `parse_cookies()`: a named `list` of strings, one per cookie in the
#'   order sent (`$` gives the first of a repeated name), empty when there are
#'   none. `set_cookie()`: `x` with the header added.
#'
#' @examples
#' app <- App() |>
#'   GET("/login", \(req) {
#'     Response("logged in") |>
#'       set_cookie("sid", "abc123", http_only = TRUE) |>
#'       set_cookie("theme", "dark", max_age = 86400)
#'   }) |>
#'   GET("/me", \(req) Response(paste("session", req@cookies$sid)))
#'
#' @name cookies
#' @export
parse_cookies := S7::new_generic("x", function(x, ...) S7::S7_dispatch())

S7::method(parse_cookies, Request) <- function(x) {
  out <- stats::setNames(list(), character())
  header <- unname(x@headers["cookie"])
  if (!length(header) || is.na(header) || !nzchar(header)) {
    return(out)
  }

  # "a=1; b=2": pairs split on ';', name and value on the first '='
  pairs <- trimws(strsplit(header, ";", fixed = TRUE)[[1L]])
  eq <- regexpr("=", pairs, fixed = TRUE)
  pairs <- pairs[eq > 0L]
  eq <- eq[eq > 0L]
  nms <- trimws(substr(pairs, 1L, eq - 1L))
  vals <- trimws(substring(pairs, eq + 1L))

  keep <- nzchar(nms)
  nms <- nms[keep]
  vals <- vals[keep]
  # RFC 6265 allows a value in double quotes
  vals <- sub('^"(.*)"$', "\\1", vals)

  stats::setNames(
    as.list(vapply(vals, cookie_decode, "", USE.NAMES = FALSE)),
    nms
  )
}

# Percent-decode, '+' kept as is. Cookies may be set by other software:
# a value that does not decode is kept as sent
cookie_decode <- function(x) {
  tryCatch(
    {
      out <- utils::URLdecode(x)
      Encoding(out) <- "UTF-8"
      if (validUTF8(out)) out else x
    },
    error = function(e) x,
    warning = function(w) x
  )
}

#' @rdname cookies
#' @export
set_cookie := S7::new_generic(
  "x",
  function(x, name, value = "", ...) S7::S7_dispatch()
)

S7::method(set_cookie, Response) <- function(
  x,
  name,
  value = "",
  max_age = NULL,
  expires = NULL,
  path = NULL,
  domain = NULL,
  secure = FALSE,
  http_only = FALSE,
  same_site = c("Lax", "Strict", "None")
) {
  if (!is_string(name) || !grepl("^[!#$%&'*+.^_`|~0-9A-Za-z-]+$", name)) {
    stop("`name` must be a single cookie name (an RFC 6265 token)")
  }
  if (!is_string(value)) {
    stop("`value` must be a single string")
  }
  same_site <- match.arg(same_site)
  if (same_site == "None" && !isTRUE(secure)) {
    stop("`same_site = \"None\"` requires `secure = TRUE`")
  }

  # reserved = TRUE also encodes ';', ',', ' ' and '"': a value cannot add
  # attributes. repeated = TRUE: otherwise a value that already contains a
  # "%20" is left as is
  out <- paste0(
    name,
    "=",
    utils::URLencode(enc2utf8(value), reserved = TRUE, repeated = TRUE)
  )
  if (!is.null(max_age)) {
    if (!is.numeric(max_age) || length(max_age) != 1L || is.na(max_age)) {
      stop("`max_age` must be a single number of seconds")
    }
    out <- c(out, paste0("Max-Age=", as.integer(max_age)))
  }
  if (!is.null(expires)) {
    out <- c(out, paste0("Expires=", http_date(expires)))
  }
  if (!is.null(path)) {
    out <- c(out, paste0("Path=", check_attr(path, "path")))
  }
  if (!is.null(domain)) {
    out <- c(out, paste0("Domain=", check_attr(domain, "domain")))
  }
  if (isTRUE(secure)) {
    out <- c(out, "Secure")
  }
  if (isTRUE(http_only)) {
    out <- c(out, "HttpOnly")
  }
  out <- c(out, paste0("SameSite=", same_site))

  x@headers <- c(x@headers, "Set-Cookie" = paste(out, collapse = "; "))
  x
}

is_string <- function(x) is.character(x) && length(x) == 1L && !is.na(x)

# Path and Domain go in as is: no ';' (would start a new attribute) or
# control characters (CR/LF would end the header)
check_attr <- function(x, arg) {
  if (!is_string(x) || grepl("[;[:cntrl:]]", x)) {
    stop(
      "`",
      arg,
      "` must be a single string without ';' or control characters"
    )
  }
  x
}

# IMF-fixdate, e.g. "Sun, 06 Nov 1994 08:49:37 GMT". Day and month names
# are spelled out: %a and %b follow the locale
http_date <- function(x) {
  if (!inherits(x, c("POSIXt", "Date")) || length(x) != 1L || is.na(x)) {
    stop("`expires` must be a single `POSIXct` or `Date`")
  }
  x <- as.POSIXlt(as.POSIXct(x), tz = "GMT")
  days <- c("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat")
  months <- c(
    "Jan",
    "Feb",
    "Mar",
    "Apr",
    "May",
    "Jun",
    "Jul",
    "Aug",
    "Sep",
    "Oct",
    "Nov",
    "Dec"
  )
  sprintf(
    "%s, %02d %s %04d %02d:%02d:%02d GMT",
    days[x$wday + 1L],
    x$mday,
    months[x$mon + 1L],
    x$year + 1900L,
    x$hour,
    x$min,
    as.integer(x$sec)
  )
}
