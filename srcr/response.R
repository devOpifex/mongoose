wrap_handler <- function(handler, params = character()) {
  force(handler)
  force(params)
  function(req) {
    names(req$headers) <- tolower(names(req$headers))
    # C sends the :param values in path order; name them, e.g. req$params$id
    names(req$params) <- params
    req$params <- as.list(req$params)
    as_response(handler(req))
  }
}

# a handler returns a string, a raw vector, or list(status, headers, body)
as_response <- function(x) {
  if (!is.list(x)) {
    x <- list(body = x)
  }
  body <- x$body %||% raw()

  type <- NULL
  if (is.raw(body)) {
    type <- "application/octet-stream"
  }

  if (is.character(body) && length(body) == 1L && !is.na(body)) {
    type <- "text/plain; charset=utf-8"
    body <- charToRaw(enc2utf8(body))
  }

  if (is.null(type)) {
    stop("body must be a `character` vector of length 1 or a `raw` vector")
  }

  status <- x$status %||% 200L
  if (length(status) != 1L || is.na(status)) {
    stop("status must be a single HTTP status code")
  }

  headers <- x$headers %||% character()
  if (length(headers) && (!is.character(headers) || is.null(names(headers)))) {
    stop("headers must be a named character vector")
  }
  # Default Content-Type from the body, unless the handler set one
  if (!"content-type" %in% tolower(names(headers))) {
    headers <- c("Content-Type" = type, headers)
  }

  list(
    status = as.integer(status),
    headers = paste0(names(headers), ": ", headers, "\r\n", collapse = ""),
    body = body
  )
}
