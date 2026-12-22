#' Response
#'
#' What every route handler returns, directly or as a promise.
#'
#' @param body `character` string or `raw` vector. A string is sent as UTF-8.
#' @param status `integer` HTTP status code.
#' @param headers Named `character` vector of response headers.
#'   `Content-Length` is set by the server. When `Content-Type` is not given
#'   and `body` is not empty, it defaults to `text/plain; charset=utf-8` for a
#'   string and `application/octet-stream` for a `raw` vector. Use
#'   [set_cookie()] to add `Set-Cookie` headers.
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

# C calls each handler as fn(server, id, req), after the app's middleware
# (see middleware()). A Response is sent at once.
# A promise (anything promises::is.promising(), e.g. a mirai or a
# coro::async() result) must resolve to a Response: wrap_handler returns NULL
# so C sends nothing yet, and sends the reply with http_reply_ once it settles.
wrap_handler <- function(
  handler,
  params = character(),
  middleware = list(),
  topics = new.env(parent = emptyenv()),
  on_error = server_error
) {
  force(handler)
  force(params)
  force(middleware)
  force(topics)
  force(on_error)

  # on_error()'s reply; falls back to server_error() if it errors or does not
  # return a Response (NULL or a promise would leave the client hanging)
  reply_error <- function(req, e) {
    res <- tryCatch(on_error(req, e), error = \(e2) server_error(req, e2))
    if (!S7::S7_inherits(res, Response)) {
      res <- server_error(
        req,
        simpleError("on_error() must return a <Response>")
      )
    }
    res
  }

  function(server, id, req) {
    # C sends a plain list; the Server lets handlers publish() to topics
    req <- as_request(req, Server(ptr = server, topics = topics), params)

    # step() and proceed() live here, per request: they share `req`, which
    # middleware may replace, so reply_error() gets it as middleware left it

    # Run middleware i onwards, then the handler: a Response or a promise of one
    step <- function(i) {
      while (i <= length(middleware)) {
        mw <- middleware[[i]]
        if (matches_prefix(req@path, mw$path)) {
          return(proceed(mw$fn(req), i))
        }
        i <- i + 1L
      }
      handler(req)
    }

    # What middleware i returned decides what runs next
    proceed <- function(out, i) {
      if (S7::S7_inherits(out, Response)) {
        return(out)
      }
      if (is.null(out)) {
        return(step(i + 1L))
      }
      if (is_promising(out)) {
        return(promises::then(
          promises::as.promise(out),
          onFulfilled = function(o) proceed(o, i)
        ))
      }
      if (S7::S7_inherits(out, Request)) {
        req <<- out
        return(step(i + 1L))
      }
      stop(
        "middleware must return a <Response>, NULL, a <Request> ",
        "or a promise of one"
      )
    }

    res <- tryCatch(
      {
        res <- step(1L)
        if (!S7::S7_inherits(res, Response) && !is_promising(res)) {
          stop("handler must return a <Response> or a promise of one")
        }
        res
      },
      error = \(e) reply_error(req, e)
    )
    # a Response, or a promise of one
    if (!is_promising(res)) {
      return(res)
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
        .Call(http_reply_, server, id, reply_error(req, e))
      })
    NULL
  }
}

# promises is only needed when a handler returns something async
is_promising <- function(x) {
  requireNamespace("promises", quietly = TRUE) && promises::is.promising(x)
}
