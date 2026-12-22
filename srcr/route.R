# One route: built by GET() and friends, validated here, flattened for C by
# flatten_routes()
Route := S7::new_class(
  package = "mongoose",
  properties = list(
    path = S7::class_character,
    method = S7::class_character,
    handler = S7::class_function,
    # list(path = NULL, fn = ) each, the shape middleware() stores
    middleware = S7::class_list,
    # NULL: use the app's
    on_error = S7::new_property(NULL | S7::class_function, default = NULL)
  ),
  validator = function(self) {
    methods <- c(
      "GET",
      "POST",
      "PUT",
      "DELETE",
      "PATCH",
      "HEAD",
      "OPTIONS",
      "ALL"
    )
    if (
      length(self@path) != 1L || is.na(self@path) || !startsWith(self@path, "/")
    ) {
      return("@path must be a single string starting with '/'")
    }
    if (length(self@method) != 1L || !self@method %in% methods) {
      return(paste0("@method must be one of ", paste(methods, collapse = ", ")))
    }
    # mongoose pattern characters: would desync the :param count sent to C
    if (grepl("[*#?]", self@path)) {
      return("@path may not contain *, # or ?")
    }
    if (length(params(self)) > 15L) {
      return("@path may have at most 15 :params")
    }
    if (anyDuplicated(params(self))) {
      return("@path :param names must be unique")
    }
    NULL
  }
)

# Names of the route's :params, e.g. "/users/:id/posts/:post" -> c("id", "post").
# A param is a whole segment starting with ":".
params <- S7::new_generic("params", "x")

S7::method(params, Route) <- function(x) {
  m <- regmatches(x@path, gregexpr("(?<=/):[^/]+", x@path, perl = TRUE))[[1L]]
  substring(m, 2L)
}

# The route's mongoose pattern: "/users/:id" -> "/users/*" (one path segment)
pattern := S7::new_generic("x")

S7::method(pattern, Route) <- function(x) {
  gsub("(?<=/):[^/]+", "*", x@path, perl = TRUE)
}

add_route <- function(
  x,
  method,
  path,
  handler,
  middleware = list(),
  on_error = NULL
) {
  if (!is.list(middleware)) {
    stop("`middleware` must be a list of functions")
  }
  for (fn in middleware) {
    check_callback(fn, "middleware", 1L)
  }
  if (!is.null(on_error)) {
    check_callback(on_error, "on_error", 2L)
  }
  x@routes <- append(
    x@routes,
    list(Route(
      path = path,
      method = method,
      handler = handler,
      middleware = lapply(middleware, \(fn) list(path = NULL, fn = fn)),
      on_error = on_error
    ))
  )
  x
}
#' Handlers
#'
#' Add a route for one HTTP method; `ALL` matches any method. Named after
#' the methods, in capitals, so they do not mask base R's `get()`, `head()`,
#' `options()` or `all()`.
#'
#' @param x An [App]
#' @param path `character` path starting with `/`. A segment starting with
#'   `:` is a parameter, e.g. `"/users/:id"`, read with `req@params$id`; at
#'   most 15, with unique names. May not contain `*`, `#` or `?`.
#' @param handler `function(req)` taking a [Request], with any locals
#'   [middleware()] set, and returning a [Response] or a promise of one:
#'   anything [promises::is.promising()] accepts, such as a `mirai::mirai()`
#'   or a `coro::async()` function's result.
#' @param ... Passed to methods. For an [App]:
#'   - `middleware`: `list` of `function(req)` run for this route only, after
#'     the app's [middleware()];
#'   - `on_error`: `function(req, error)` used for this route instead of the
#'     app's [on_error()].
#'
#' @examples
#' app <- App() |>
#'   GET("/hello", \(req) Response("Hello")) |>
#'   POST("/echo", \(req) Response(req@body)) |>
#'   GET("/users/:id", \(req) Response(paste("User", req@params$id)))
#'
#' # middleware and error handler for one route
#' auth <- \(req) {
#'   if (is.na(req@headers["x-token"])) Response("Unauthorized", 401L)
#' }
#' app <- App() |>
#'   GET(
#'     "/admin",
#'     \(req) Response("Admin"),
#'     middleware = list(auth),
#'     on_error = \(req, error) Response("Admin failed", 500L)
#'   )
#'
#' @name handlers
#' @export
GET := S7::new_generic("x", function(x, path, handler, ...) S7::S7_dispatch())

#' @rdname handlers
#' @export
POST := S7::new_generic("x", function(x, path, handler, ...) S7::S7_dispatch())

#' @rdname handlers
#' @export
PUT := S7::new_generic("x", function(x, path, handler, ...) S7::S7_dispatch())

#' @rdname handlers
#' @export
DELETE := S7::new_generic("x", function(x, path, handler, ...) {
  S7::S7_dispatch()
})

#' @rdname handlers
#' @export
PATCH := S7::new_generic("x", function(x, path, handler, ...) S7::S7_dispatch())

#' @rdname handlers
#' @export
HEAD := S7::new_generic("x", function(x, path, handler, ...) S7::S7_dispatch())

#' @rdname handlers
#' @export
OPTIONS := S7::new_generic("x", function(x, path, handler, ...) {
  S7::S7_dispatch()
})

#' @rdname handlers
#' @export
ALL := S7::new_generic("x", function(x, path, handler, ...) S7::S7_dispatch())

S7::method(GET, App) <- function(
  x,
  path,
  handler,
  middleware = list(),
  on_error = NULL
) {
  add_route(x, "GET", path, handler, middleware, on_error)
}
S7::method(POST, App) <- function(
  x,
  path,
  handler,
  middleware = list(),
  on_error = NULL
) {
  add_route(x, "POST", path, handler, middleware, on_error)
}
S7::method(PUT, App) <- function(
  x,
  path,
  handler,
  middleware = list(),
  on_error = NULL
) {
  add_route(x, "PUT", path, handler, middleware, on_error)
}
S7::method(DELETE, App) <- function(
  x,
  path,
  handler,
  middleware = list(),
  on_error = NULL
) {
  add_route(x, "DELETE", path, handler, middleware, on_error)
}
S7::method(PATCH, App) <- function(
  x,
  path,
  handler,
  middleware = list(),
  on_error = NULL
) {
  add_route(x, "PATCH", path, handler, middleware, on_error)
}
S7::method(HEAD, App) <- function(
  x,
  path,
  handler,
  middleware = list(),
  on_error = NULL
) {
  add_route(x, "HEAD", path, handler, middleware, on_error)
}
S7::method(OPTIONS, App) <- function(
  x,
  path,
  handler,
  middleware = list(),
  on_error = NULL
) {
  add_route(x, "OPTIONS", path, handler, middleware, on_error)
}
S7::method(ALL, App) <- function(
  x,
  path,
  handler,
  middleware = list(),
  on_error = NULL
) {
  add_route(x, "ALL", path, handler, middleware, on_error)
}
