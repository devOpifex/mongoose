#' Parse a form body
#'
#' Parse the body of a request sent as `multipart/form-data` (file uploads)
#' or `application/x-www-form-urlencoded` (plain HTML forms).
#'
#' @param req The request a [Route] handler receives.
#'
#' @return A named `list`, one entry per field in the order sent; a repeated
#'   name appears more than once (`$` gives the first). A plain field is a
#'   `character` string, an uploaded file a `list` with `filename` and `data`
#'   (`raw`).
#'
#' @name parse_form
#' @export
parse_multipart <- function(req) {
  .Call(form_multipart_, req$body)
}

#' @rdname parse_form
#' @export
parse_urlencoded <- function(req) {
  .Call(form_urlencoded_, req$body)
}
