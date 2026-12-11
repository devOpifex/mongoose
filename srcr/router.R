#' Router
#'
#' @param base_path `character` base path
#' @param routes [Routes] of routes
#'
#' @export
Router <- S7::new_class(
  "Router",
  package = "mongoose",
  properties = list(
    base_path = S7::class_character,
    routes = Routes
  )
)

S7::method(add, list(Router, Route)) <- function(x, route) {
  x@routes <- add(x@routes, route)
  x
}
