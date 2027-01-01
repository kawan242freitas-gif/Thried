#ifndef PIXEL_CORE_H
#define PIXEL_CORE_H
#include <stdbool.h>
#include <stdint.h>
bool pixel_validate_message(const char *text);
uint32_t pixel_core_version(void);
double pixel_header_snap(double start, double proposed, double maximum);
#endif
