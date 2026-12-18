#' Application
#'
#' @param routes [Routes] of routes
#' @param static `list` set by [static()]
#' @param websocket `list` set by [websocket()]
#' @param on_stop `function` set by [on_stop()]
#' @param middleware `list` set by [middleware()]
#' @param max_body `numeric` set by [max_body()], defaults to 3 MB
#' @param not_found `function` set by [not_found()], or `NULL` for the
#'   built-in 404
#'
#' @export
App := S7::new_class(
  package = "mongoose",
  properties = list(
    routes = Routes,
    static = S7::class_list,
    websocket = S7::class_list,
    on_stop = S7::class_function,
    middleware = S7::class_list,
    max_body = S7::new_property(S7::class_numeric, default = 3 * 1024^2),
    not_found = S7::new_property(NULL | S7::class_function, default = NULL)
  )
)
