#' Application
#'
#' @param routes [Router] of routes
#' @param static `list` set by [static()]
#'
#' @export
App := S7::new_class(
  package = "mongoose",
  properties = list(
    routes = Router,
    static = S7::class_list
  )
)
