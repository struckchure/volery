"""Offline fixture oracle; not used by the V build or tests.

Usage: python3 mesh/testdata/regenerate_mikktspace.py /path/to/MikkTSpace
Writes the regenerated fixture to stdout. Requires a C compiler and the pinned
upstream mikktspace.c/.h; see ../MIKKTSPACE.md. Never downloads source.
"""

import pathlib
import subprocess
import sys
import tempfile


HARNESS = r"""
#include <stdio.h>
#include <string.h>
#include "mikktspace.h"
static float data[3000][8];
static int count;
static int faces(const SMikkTSpaceContext *c) { return count / 3; }
static int verts(const SMikkTSpaceContext *c, int f) { return 3; }
static void pos(const SMikkTSpaceContext *c, float *v, int f, int k) {
    memcpy(v, data[f * 3 + k], 12);
}
static void norm(const SMikkTSpaceContext *c, float *v, int f, int k) {
    memcpy(v, data[f * 3 + k] + 3, 12);
}
static void uv(const SMikkTSpaceContext *c, float *v, int f, int k) {
    memcpy(v, data[f * 3 + k] + 6, 8);
}
static void out(const SMikkTSpaceContext *c, const float *v,
                float s, int f, int k) {
    for (int j = 0; j < 8; j++) printf("%.9g ", data[f * 3 + k][j]);
    printf("%.9g %.9g %.9g %.9g\n", v[0], v[1], v[2], s);
}
int main(void) {
    SMikkTSpaceInterface i = {0};
    i.m_getNumFaces = faces;
    i.m_getNumVerticesOfFace = verts;
    i.m_getPosition = pos;
    i.m_getNormal = norm;
    i.m_getTexCoord = uv;
    i.m_setTSpaceBasic = out;
    SMikkTSpaceContext c = {&i, 0};
    while (count < 3000 && scanf("%f", &data[count][0]) == 1) {
        for (int j = 1; j < 8; j++)
            if (scanf("%f", &data[count][j]) != 1) return 2;
        count++;
    }
    return !genTangSpaceDefault(&c);
}
"""


def main():
    upstream = pathlib.Path(sys.argv[1]).resolve()
    fixture = pathlib.Path(__file__).with_name("mikktspace.txt").read_text()
    with tempfile.TemporaryDirectory() as directory:
        directory = pathlib.Path(directory)
        harness = directory / "oracle.c"
        harness.write_text(HARNESS)
        binary = directory / "oracle"
        subprocess.run(
            ["cc", "-O0", "-I", str(upstream), str(harness),
             str(upstream / "mikktspace.c"), "-lm", "-o", str(binary)],
            check=True,
        )
        for section in fixture.split("case ")[1:]:
            name, *rows = section.strip().splitlines()
            inputs = "\n".join(" ".join(row.split()[:8]) for row in rows)
            result = subprocess.check_output([str(binary)], input=inputs, text=True)
            print("case " + name)
            print(result, end="")


if __name__ == "__main__":
    main()
