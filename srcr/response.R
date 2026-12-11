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

# A handler returns a string, a raw vector, or list(status, headers, body)
as_response <- function(x) {
  if (!is.list(x)) {
    x <- list(body = x)
  }
  body <- x$body %||% raw()

  if (is.raw(body)) {
    type <- "application/octet-stream"
  } else if (is.character(body) && length(body) == 1L && !is.na(body)) {
    type <- "text/plain; charset=utf-8"
    body <- charToRaw(enc2utf8(body))
  } else {
    stop("body must be a single string or a raw vector")
  }

  status <- x$status %||% 200L
  if (length(status) != 1L || is.na(status) || status < 100 || status > 599) {
    stop("status must be a single HTTP status code (100-599)")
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
