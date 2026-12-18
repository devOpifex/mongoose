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
