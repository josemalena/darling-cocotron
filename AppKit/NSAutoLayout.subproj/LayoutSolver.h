/*
 This file is part of Darling.

 Copyright (C) 2026 Darling developers

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

// Fork: solver de restricciones lineales (Cassowary, el algoritmo de Badros,
// Borning y Stuckey que usa Auto Layout) en C puro, para el motor de layout de
// NSView y para probarlo en Linux sin AppKit. Sigue la estructura de kiwi
// (simplex incremental con variables de holgura, de error y dummy), sin
// variables de edición: el motor arma el sistema entero cada vez.

#ifndef LAYOUTSOLVER_H
#define LAYOUTSOLVER_H

typedef struct LayoutSolver LayoutSolver;

enum {
    LayoutRelationLessOrEqual = -1,
    LayoutRelationEqual = 0,
    LayoutRelationGreaterOrEqual = 1,
};

// La prioridad de Auto Layout: 1000 es obligatoria; menos, preferencia.
#define LayoutPriorityRequired 1000.0

LayoutSolver *LayoutSolverCreate(void);
void LayoutSolverDestroy(LayoutSolver *solver);

// Una variable nueva, sin restricción de signo. Devuelve su número.
int LayoutSolverNewVariable(LayoutSolver *solver);

// Σ coefs[i]·vars[i] + constant  (relación)  0, con esa prioridad (0..1000;
// puede no ser entera para las preferencias del motor, como los «stays»).
// Devuelve 1 si entró. Una obligatoria que choca con las ya puestas no entra
// y devuelve 0 (el sistema sigue como estaba); quien llama decide si la
// vuelve a poner con prioridad menor, como hace AppKit al «romperla».
int LayoutSolverAddConstraint(LayoutSolver *solver, const int *vars, const double *coefs,
                              int count, double constant, int relation, double priority);

// El valor de la variable en la solución actual.
double LayoutSolverValue(LayoutSolver *solver, int variable);

#endif
