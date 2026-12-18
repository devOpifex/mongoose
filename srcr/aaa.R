#' @useDynLib mongoose, .registration = TRUE
#' @importFrom S7 :=
NULL

# S7 methods on generics from other packages (e.g. base print) are only
# registered when the package loads
.onLoad <- function(libname, pkgname) {
  S7::methods_register()
}
