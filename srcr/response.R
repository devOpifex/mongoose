wrap_handler <- function(handler) {
  force(handler)
  function(req) {
    names(req$headers) <- tolower(names(req$headers))
    as_response(handler(req))
  }
}

as_response <- function(x) {
  if (is.raw(x)) {
    type <- "application/octet-stream"
  } else if (is.character(x) && length(x) == 1L && !is.na(x)) {
    type <- "text/plain; charset=utf-8"
    x <- charToRaw(enc2utf8(x))
  } else {
    stop("body must be a single string or a raw vector")
  }

  list(
    status = 200L,
    headers = paste0("Content-Type: ", type, "\r\n"),
    body = x
  )
}
