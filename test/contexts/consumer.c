#include <runtime.h>
#include "generated.h"

int target_value(void) { return GENERATED_VALUE + runtime_value(); }
