#' Application
#'
#' @param routes [Routes] of routes
#' @param static `list` set by [static()]
#' @param websocket `list` set by [websocket()]
#' @param on_stop `function` set by [on_stop()]
#' @param middleware `list` set by [middleware()]
#'
#' @export
App := S7::new_class(
  package = "mongoose",
  properties = list(
    routes = Routes,
    static = S7::class_list,
    websocket = S7::class_list,
    on_stop = S7::class_function,
    middleware = S7::class_list
  )
)
