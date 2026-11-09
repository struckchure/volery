// Fixture for cinterop_test.v: a C struct with fields V does not declare.
typedef struct cap_inner {
    int a;
    float b[3];
} cap_inner;

typedef struct cap_desc {
    int x;
    int skipped_field;
    cap_inner items[4];
    const char* label;
} cap_desc;

typedef enum cap_color {
    CAP_COLOR_DEFAULT = 0,
    CAP_COLOR_RED = 7,
    CAP_COLOR_BLUE = 9,
} cap_color;

static int cap_sum(const cap_desc* d) {
    int s = d->x + d->skipped_field;
    for (int i = 0; i < 4; i++) { s += d->items[i].a; }
    return s;
}
