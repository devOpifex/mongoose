#' Add
#'
#' @param x [App] to add to
#' @param route [Route] to add
#' @param ... Passed to methods.
#'
#' @export
add <- S7::new_generic("add", c("x", "route"))
