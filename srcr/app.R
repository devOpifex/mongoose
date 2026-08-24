#' Application
#'
#' @param routes [Router] of routes
#'
#' @export
App <- S7::new_class(
  "App",
  package = "mongoose",
  properties = list(
    routes = Router
  )
)
