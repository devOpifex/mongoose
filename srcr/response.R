#' Response
#'
#' What every route handler returns.
#'
#' @param body `character` string or `raw` vector. A string is sent as UTF-8.
#' @param status `integer` HTTP status code.
#' @param headers Named `character` vector of response headers.
#'   `Content-Length` is set by the server. When `Content-Type` is not given
#'   and `body` is not empty, it defaults to `text/plain; charset=utf-8` for a
#'   string and `application/octet-stream` for a `raw` vector.
#'
#' @export
Response := S7::new_class(
  package = "mongoose",
  properties = list(
    status = S7::class_integer,
    headers = S7::class_character,
    body = S7::class_character | S7::class_raw
  ),
  constructor = function(body = raw(), status = 200L, headers = character()) {
    # default Content-Type from the body, unless one is given
    if (length(body) && !"content-type" %in% tolower(names(headers))) {
      type <- if (is.character(body)) {
        "text/plain; charset=utf-8"
      } else {
        "application/octet-stream"
      }
      headers <- c("Content-Type" = type, headers)
    }

    S7::new_object(
      S7::S7_object(),
      status = as.integer(status),
      headers = headers,
      body = body
    )
  },
  validator = function(self) {
    status <- self@status
    if (
      length(status) != 1L || is.na(status) || status < 100L || status > 599L
    ) {
      return("@status must be a single HTTP status code (100-599)")
    }

    body <- self@body
    if (is.character(body) && (length(body) != 1L || is.na(body))) {
      return("@body must be a single string or a `raw` vector")
    }

    headers <- self@headers
    if (!length(headers)) {
      return(NULL)
    }
    nms <- names(headers)
    if (is.null(nms) || anyNA(nms) || any(nms == "") || anyNA(headers)) {
      return("@headers must be a named `character` vector without NAs")
    }
    # a CR or LF would end the header early and let a value inject others
    if (any(grepl("[\r\n]", c(nms, headers)))) {
      return("@headers names and values may not contain CR or LF")
    }
    if ("content-length" %in% tolower(nms)) {
      return("@headers may not set Content-Length, the server sets it")
    }
    NULL
  }
)

wrap_handler <- function(handler, params = character()) {
  force(handler)
  force(params)

  function(req) {
    names(req$headers) <- tolower(names(req$headers))
    # C sends the :param values in path order; name them, e.g. req$params$id
    names(req$params) <- params
    req$params <- as.list(req$params)
    res <- handler(req)
    if (!S7::S7_inherits(res, Response)) {
      stop("handler must return a <Response>")
    }
    res
  }
}
