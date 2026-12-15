#' Route
#'
#' @param path `character` path
#' @param method `character` method
#' @param handler `function` taking the request, returning a [Response] or a
#'   promise of one: anything [promises::is.promising()] accepts, such as a
#'   `mirai::mirai()` or a `coro::async()` function's result. The request is
#'   a `list` with `method`, `path`, `query`, `headers` (named `character`,
#'   lowercase names), `body` (a `raw` vector: use `rawToChar()` for text,
#'   [parse_multipart()] or [parse_urlencoded()] for forms) and `params` (a
#'   `list` of the path's `:param` values).
#'
#' @export
Route := S7::new_class(
  package = "mongoose",
  properties = list(
    path = S7::class_character,
    method = S7::class_character,
    handler = S7::class_function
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

#' Routes
#'
#' @param routes `list` of [Route] objects
#'
#' @export
Routes := S7::new_class(
  package = "mongoose",
  properties = list(
    routes = S7::class_list
  ),
  validator = function(self) {
    ok <- vapply(self@routes, \(x) S7::S7_inherits(x, Route), logical(1))
    if (!base::all(ok)) {
      return("all elements of @routes must be <Route> objects")
    }
    NULL
  }
)

S7::method(add, list(Routes, Route)) <- function(x, route) {
  x@routes <- append(x@routes, route)
  x
}

#' Handlers
#'
#' @param x A Routes object
#' @param ... Passed to methods.
#'
#' @name handlers
#' @export
get := S7::new_generic("x")

#' @rdname handlers
#' @export
post := S7::new_generic("x")

#' @rdname handlers
#' @export
put := S7::new_generic("x")

#' @rdname handlers
#' @export
delete := S7::new_generic("x")

#' @rdname handlers
#' @export
patch := S7::new_generic("x")

#' @rdname handlers
#' @export
head := S7::new_generic("x")

#' @rdname handlers
#' @export
options := S7::new_generic("x")

#' @rdname handlers
#' @export
all := S7::new_generic("x")

GET <- function(path, handler) {
  Route(path = path, method = "GET", handler = handler)
}
POST <- function(path, handler) {
  Route(path = path, method = "POST", handler = handler)
}
PUT <- function(path, handler) {
  Route(path = path, method = "PUT", handler = handler)
}
DELETE <- function(path, handler) {
  Route(path = path, method = "DELETE", handler = handler)
}
PATCH <- function(path, handler) {
  Route(path = path, method = "PATCH", handler = handler)
}
HEAD <- function(path, handler) {
  Route(path = path, method = "HEAD", handler = handler)
}
OPTIONS <- function(path, handler) {
  Route(path = path, method = "OPTIONS", handler = handler)
}
ALL <- function(path, handler) {
  Route(path = path, method = "ALL", handler = handler)
}

S7::method(get, Routes) <- function(x, path, handler) {
  x@routes <- append(x@routes, GET(path, handler))
  x
}
S7::method(post, Routes) <- function(x, path, handler) {
  x@routes <- append(x@routes, POST(path, handler))
  x
}
S7::method(put, Routes) <- function(x, path, handler) {
  x@routes <- append(x@routes, PUT(path, handler))
  x
}
S7::method(delete, Routes) <- function(x, path, handler) {
  x@routes <- append(x@routes, DELETE(path, handler))
  x
}
S7::method(patch, Routes) <- function(x, path, handler) {
  x@routes <- append(x@routes, PATCH(path, handler))
  x
}
S7::method(head, Routes) <- function(x, path, handler) {
  x@routes <- append(x@routes, HEAD(path, handler))
  x
}
S7::method(options, Routes) <- function(x, path, handler) {
  x@routes <- append(x@routes, OPTIONS(path, handler))
  x
}
S7::method(all, Routes) <- function(x, path, handler) {
  x@routes <- append(x@routes, ALL(path, handler))
  x
}
