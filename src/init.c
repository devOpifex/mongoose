#include <R.h>
#include <Rinternals.h>

extern SEXP run_();

static const R_CallMethodDef CallEntries[] = {
  {"run_", (DL_FUNC) &run_, 0},
  {NULL , NULL, 0}
};

void R_init_mongoose(DllInfo *dll) {
  R_registerRoutines(
    dll,      // DllInfo
    NULL,      // .C
    CallEntries,  // .Call
    NULL,      // Fortran
    NULL       // External
  );
  R_useDynamicSymbols(dll, FALSE);
}
