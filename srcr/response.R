#' Response
#'
#' What every route handler returns, directly or as a promise.
#'
#' @param body `character` string, `raw` vector, or htmltools tags
#'   ([htmltools::tags], [htmltools::tagList()], [htmltools::HTML()]). A
#'   string is sent as UTF-8. Tags are rendered to HTML; a full document (with
#'   an `<html>` tag) gets its `htmlDependencies` written into its `<head>`.
#' @param status `integer` HTTP status code.
#' @param headers Named `character` vector of response headers.
#'   `Content-Length` is set by the server. When `Content-Type` is not given
#'   and `body` is not empty, it defaults to `text/html; charset=utf-8` for
#'   htmltools tags, `text/plain; charset=utf-8` for a string and
#'   `application/octet-stream` for a `raw` vector. Use [set_cookie()] to
#'   add `Set-Cookie` headers.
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
    html <- is_htmltools(body)
    if (html) {
      body <- render_html(body)
    }

    # default Content-Type from the body, unless one is given
    if (length(body) && !"content-type" %in% tolower(names(headers))) {
      type <- if (html) {
        "text/html; charset=utf-8"
      } else if (is.character(body)) {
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

# C calls each handler as fn(server, id, req), after the app's middleware
# (see middleware()). A Response is sent at once.
# A promise (anything promises::is.promising(), e.g. a mirai or a
# coro::async() result) must resolve to a Response: wrap_handler returns NULL
# so C sends nothing yet, and sends the reply with http_reply_ once it settles.
wrap_handler <- function(
  handler,
  params = character(),
  middleware = list(),
  topics = new.env(parent = emptyenv())
) {
  force(handler)
  force(params)
  force(middleware)
  force(topics)

  # Run middleware i onwards, then the handler: a Response or a promise of one
  step <- function(i, req) {
    while (i <= length(middleware)) {
      mw <- middleware[[i]]
      if (matches_prefix(req$path, mw$path)) {
        return(proceed(mw$fn(req), i, req))
      }
      i <- i + 1L
    }
    handler(req)
  }

  # What middleware i returned decides what runs next
  proceed <- function(out, i, req) {
    if (S7::S7_inherits(out, Response)) {
      return(out)
    }
    if (is.null(out)) {
      return(step(i + 1L, req))
    }
    if (is_promising(out)) {
      return(promises::then(
        promises::as.promise(out),
        onFulfilled = function(o) proceed(o, i, req)
      ))
    }
    if (is.list(out)) {
      return(step(i + 1L, out))
    }
    stop(
      "middleware must return a <Response>, NULL, the request ",
      "or a promise of one"
    )
  }

  function(server, id, req) {
    names(req$headers) <- tolower(names(req$headers))
    # C sends the :param values in path order; name them, e.g. req$params$id
    names(req$params) <- params
    req$params <- as.list(req$params)
    # so handlers (and middleware) can publish() to websocket topics
    req$server <- Server(ptr = server, topics = topics)
    res <- step(1L, req)
    if (S7::S7_inherits(res, Response)) {
      return(res)
    }
    if (!is_promising(res)) {
      stop("handler must return a <Response> or a promise of one")
    }

    promises::then(
      promises::as.promise(res),
      onFulfilled = function(res) {
        if (!S7::S7_inherits(res, Response)) {
          stop("handler's promise must resolve to a <Response>")
        }
        .Call(http_reply_, server, id, res)
      }
    ) |>
      promises::catch(function(e) {
        # we are going to need proper logging eventually
        cat("Error in handler: ", conditionMessage(e), "\n", file = stderr())
        .Call(
          http_reply_,
          server,
          id,
          Response("Internal server error\n", 500L)
        )
      })
    NULL
  }
}

# promises is only needed when a handler returns something async
is_promising <- function(x) {
  requireNamespace("promises", quietly = TRUE) && promises::is.promising(x)
}
