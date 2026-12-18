#' Parse a form body
#'
#' Parse the body of a request sent as `multipart/form-data` (file uploads)
#' or `application/x-www-form-urlencoded` (plain HTML forms).
#'
#' @param x A [Request].
#' @param ... Passed to methods.
#'
#' @return A named `list`, one entry per field in the order sent; a repeated
#'   name appears more than once (`$` gives the first). A plain field is a
#'   `character` string, an uploaded file a `list` with `filename` and `data`
#'   (`raw`).
#'
#' @name parse_form
#' @export
parse_multipart := S7::new_generic("x", function(x, ...) S7::S7_dispatch())

S7::method(parse_multipart, Request) <- function(x) {
  .Call(form_multipart_, x@body)
}

#' @rdname parse_form
#' @export
parse_urlencoded := S7::new_generic("x", function(x, ...) S7::S7_dispatch())

S7::method(parse_urlencoded, Request) <- function(x) {
  .Call(form_urlencoded_, x@body)
}

#' Parse the query string
#'
#' Parse the query string of a request, e.g. `"page=2&sort=name"`, decoding
#' `%XX` escapes and `+` as a space.
#'
#' @param x A [Request].
#' @param ... Passed to methods.
#'
#' @return A named `list` of `character` strings, one entry per field in the
#'   order sent; a repeated name appears more than once (`$` gives the first).
#'   A field without `=` has an empty value. An empty `list` when there is no
#'   query.
#'
#' @examples
#' routes <- Routes() |>
#'   GET("/search", \(req) {
#'     q <- parse_query(req)
#'     Response(paste("Page", q$page))
#'   })
#'
#' @export
parse_query := S7::new_generic("x", function(x, ...) S7::S7_dispatch())

S7::method(parse_query, Request) <- function(x) {
  .Call(form_urlencoded_, charToRaw(x@query))
}
