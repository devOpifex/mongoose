# default on_error(): log the error, reply with a plain 500
server_error <- function(req, error) {
  cat("Error in handler: ", conditionMessage(error), "\n", file = stderr())
  Response("Internal server error\n", 500L)
}

#' Application
#'
#' @param routes `list` of routes, added with [GET()] and the other
#'   [handlers]; not set by hand
#' @param static `list` of directories set by [static()], keyed by target
#' @param websocket `list` set by [websocket()]
#' @param on_stop `function` set by [on_stop()]
#' @param middleware `list` set by [middleware()]
#' @param max_body `numeric` set by [max_body()], defaults to 3 MB
#' @param not_found `function` set by [not_found()], or `NULL` for the
#'   built-in 404
#' @param on_error `function(req, error)` set by [on_error()], defaults to a
#'   plain `500 Internal Server Error`
#'
#' @export
App := S7::new_class(
  package = "mongoose",
  properties = list(
    routes = S7::class_list,
    static = S7::class_list,
    websocket = S7::class_list,
    on_stop = S7::class_function,
    middleware = S7::class_list,
    max_body = S7::new_property(S7::class_numeric, default = 3 * 1024^2),
    not_found = S7::new_property(NULL | S7::class_function, default = NULL),
    on_error = S7::new_property(
      S7::class_function,
      default = quote(server_error)
    )
  ),
  validator = function(self) {
    ok <- vapply(self@routes, \(x) S7::S7_inherits(x, Route), logical(1))
    if (!base::all(ok)) {
      return("all elements of @routes must be <Route> objects")
    }
    NULL
  }
)
