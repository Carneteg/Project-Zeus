import {
  DNAWorkspace,
  EntityNode,
  EntityProperty,
  Expression,
  Id,
  EngineErrorResponse,
  EngineErrorCode,
  PropertyType,
} from "./dna-schema";

export interface ValidationIssue {
  code: EngineErrorCode;
  message: string;
  path: string;
  expectedType?: string;
  actualType?: string;
}

export interface CompilationResult {
  valid: boolean;
  issues: ValidationIssue[];
  /** Mappar propertyId -> { entityId, property } för snabb O(1) uppslagning i runtime */
  propertyIndex: Map<Id, { entityId: Id; propName: string; prop: EntityProperty }>;
  /** Mängd av propertyIds som styrs av en StateMachine och ALDRIG får ändras med SET */
  machineBoundProperties: Set<Id>;
}

export class SemanticCompiler {
  public static compile(dna: DNAWorkspace): CompilationResult {
    const issues: ValidationIssue[] = [];
    const entityMap = new Map<Id, EntityNode>();
    const entityNames = new Set<string>();
    const propertyIndex = new Map<Id, { entityId: Id; propName: string; prop: EntityProperty }>();
    const machineBoundProperties = new Set<Id>();

    // 1. Validera schemaVersion (AT-04)
    if (dna.schemaVersion !== "2.0.0") {
      issues.push({
        code: "DNA_SCHEMA_INVALID",
        message: `Unsupported schemaVersion: ${String(dna.schemaVersion)}`,
        path: "/schemaVersion",
      });
    }

    // 2. Indexera och validera Entiteter & Properties
    dna.entities.forEach((entity, eIdx) => {
      const ePath = `/entities/${eIdx}`;
      if (entity == null || typeof entity !== "object") {
        issues.push({
          code: "DNA_SCHEMA_INVALID",
          message: `entities[${eIdx}] must be an object`,
          path: ePath,
        });
        return;
      }
      if (entityMap.has(entity.id)) {
        issues.push({
          code: "DNA_SCHEMA_INVALID",
          message: `Duplicate entity ID: ${entity.id}`,
          path: `${ePath}/id`,
        });
      }
      if (entityNames.has(entity.name)) {
        issues.push({
          code: "DNA_SCHEMA_INVALID",
          message: `Duplicate entity name: ${entity.name}`,
          path: `${ePath}/name`,
        });
      }
      entityMap.set(entity.id, entity);
      entityNames.add(entity.name);

      for (const [propName, prop] of Object.entries(entity.properties)) {
        const pPath = `${ePath}/properties/${propName}`;
        if (propertyIndex.has(prop.id)) {
          issues.push({
            code: "DNA_SCHEMA_INVALID",
            message: `Duplicate property ID: ${prop.id}`,
            path: `${pPath}/id`,
          });
        }
        propertyIndex.set(prop.id, { entityId: entity.id, propName, prop });

        // Typ-specifika tvång (§5.5)
        if (prop.type === "Enum") {
          if (!prop.enumOptions || prop.enumOptions.length === 0) {
            issues.push({
              code: "DNA_SCHEMA_INVALID",
              message: `Enum property '${propName}' must have non-empty enumOptions.`,
              path: `${pPath}/enumOptions`,
            });
          }
        } else if (prop.enumOptions) {
          issues.push({
            code: "DNA_SCHEMA_INVALID",
            message: `Property '${propName}' of type ${prop.type} cannot have enumOptions.`,
            path: `${pPath}/enumOptions`,
          });
        }

        if (prop.type === "Computed") {
          if (!prop.formula) {
            issues.push({
              code: "DNA_SCHEMA_INVALID",
              message: `Computed property '${propName}' requires a formula.`,
              path: `${pPath}/formula`,
            });
          }
        } else if (prop.formula) {
          issues.push({
            code: "DNA_SCHEMA_INVALID",
            message: `Non-computed property '${propName}' cannot have a formula.`,
            path: `${pPath}/formula`,
          });
        }

        if (prop.type === "Currency" && !prop.currencyCode) {
          issues.push({
            code: "DNA_SCHEMA_INVALID",
            message: `Currency property '${propName}' requires an ISO 4217 currencyCode.`,
            path: `${pPath}/currencyCode`,
          });
        }

        if (prop.type === "Vector" && (!prop.vectorDimension || prop.vectorDimension <= 0)) {
          issues.push({
            code: "DNA_SCHEMA_INVALID",
            message: `Vector property '${propName}' requires a positive vectorDimension.`,
            path: `${pPath}/vectorDimension`,
          });
        }
      }
    });

    // 3. Validera Kanter (GraphEdges)
    dna.edges.forEach((edge, idx) => {
      const path = `/edges/${idx}`;
      if (!entityMap.has(edge.fromEntityId)) {
        issues.push({
          code: "DNA_REF_NOT_FOUND",
          message: `Edge fromEntityId '${edge.fromEntityId}' not found.`,
          path: `${path}/fromEntityId`,
        });
      }
      if (!entityMap.has(edge.toEntityId)) {
        issues.push({
          code: "DNA_REF_NOT_FOUND",
          message: `Edge toEntityId '${edge.toEntityId}' not found.`,
          path: `${path}/toEntityId`,
        });
      }
    });

    // 4. Validera StateMachines (§5.7, AT-20)
    const pulseIds = new Set(dna.pulses.map((p) => p.id));
    const roleIds = new Set(dna.roles.map((r) => r.id));

    dna.stateMachines.forEach((sm, idx) => {
      const path = `/stateMachines/${idx}`;
      if (!entityMap.has(sm.bindEntityId)) {
        issues.push({
          code: "DNA_REF_NOT_FOUND",
          message: `StateMachine bindEntityId '${sm.bindEntityId}' not found.`,
          path: `${path}/bindEntityId`,
        });
      }
      const boundProp = propertyIndex.get(sm.bindEnumPropertyId);
      if (!boundProp || boundProp.entityId !== sm.bindEntityId) {
        issues.push({
          code: "DNA_REF_NOT_FOUND",
          message: `StateMachine bindEnumPropertyId '${sm.bindEnumPropertyId}' not found on entity.`,
          path: `${path}/bindEnumPropertyId`,
        });
      } else {
        if (boundProp.prop.type !== "Enum") {
          issues.push({
            code: "DNA_TYPE_MISMATCH",
            message: `StateMachine must bind to an Enum property.`,
            path: `${path}/bindEnumPropertyId`,
            expectedType: "Enum",
            actualType: boundProp.prop.type,
          });
        }
        if (machineBoundProperties.has(sm.bindEnumPropertyId)) {
          issues.push({
            code: "DNA_SCHEMA_INVALID",
            message: `At most one StateMachine may bind to property '${sm.bindEnumPropertyId}'.`,
            path: `${path}/bindEnumPropertyId`,
          });
        }
        machineBoundProperties.add(sm.bindEnumPropertyId);

        const options = new Set(boundProp.prop.enumOptions ?? []);
        if (!options.has(sm.initialState)) {
          issues.push({
            code: "DNA_SCHEMA_INVALID",
            message: `initialState '${sm.initialState}' is not in enumOptions.`,
            path: `${path}/initialState`,
          });
        }

        // Kontrollera transitions och nåbarhet
        const reachable = new Set<string>([sm.initialState]);
        sm.transitions.forEach((tr, tIdx) => {
          const tPath = `${path}/transitions/${tIdx}`;
          if (tr == null || typeof tr !== "object") {
            issues.push({
              code: "DNA_SCHEMA_INVALID",
              message: `transitions[${tIdx}] must be an object`,
              path: tPath,
            });
            return;
          }
          if (!Array.isArray(tr.allowedRoles)) {
            issues.push({
              code: "DNA_SCHEMA_INVALID",
              message: `transitions[${tIdx}].allowedRoles must be an array`,
              path: `${tPath}/allowedRoles`,
            });
            return;
          }
          if (!Array.isArray(tr.guards)) {
            issues.push({
              code: "DNA_SCHEMA_INVALID",
              message: `transitions[${tIdx}].guards must be an array`,
              path: `${tPath}/guards`,
            });
            return;
          }
          if (!options.has(tr.from) || !options.has(tr.to)) {
            issues.push({
              code: "DNA_SCHEMA_INVALID",
              message: `Transition '${tr.from}' -> '${tr.to}' uses states outside enumOptions.`,
              path: tPath,
            });
          }
          reachable.add(tr.to);
          tr.allowedRoles.forEach((rId) => {
            if (!roleIds.has(rId)) {
              issues.push({
                code: "DNA_REF_NOT_FOUND",
                message: `Transition allowedRole '${rId}' not found.`,
                path: `${tPath}/allowedRoles`,
              });
            }
          });
          if (tr.triggerPulseId && !pulseIds.has(tr.triggerPulseId)) {
            issues.push({
              code: "DNA_REF_NOT_FOUND",
              message: `Transition triggerPulseId '${tr.triggerPulseId}' not found.`,
              path: `${tPath}/triggerPulseId`,
            });
          }
          tr.guards.forEach((g, gIdx) => {
            this.validateExpression(g, `${tPath}/guards/${gIdx}`, propertyIndex, issues, true);
          });
        });

        // Alla enumOptions måste vara nåbara vid aktivering (§5.7 regel 8)
        for (const opt of options) {
          if (!reachable.has(opt)) {
            issues.push({
              code: "DNA_SCHEMA_INVALID",
              message: `Unreachable state '${opt}' in StateMachine '${sm.name}'.`,
              path: `${path}/transitions`,
            });
          }
        }
      }
    });

    // 5. Validera Computed-formler & DAG-cykler (AT-07)
    this.validateComputedDAG(propertyIndex, issues);

    // 6. Validera Pulser, Guards och Mutationer (AT-06, AT-20)
    const bridgeIds = new Set(dna.bridges.map((b) => b.id));
    dna.pulses.forEach((pulse, pIdx) => {
      const pPath = `/pulses/${pIdx}`;
      if (pulse == null || typeof pulse !== "object") {
        issues.push({
          code: "DNA_SCHEMA_INVALID",
          message: `pulses[${pIdx}] must be an object`,
          path: pPath,
        });
        return;
      }
      if (!pulse.trigger || typeof pulse.trigger !== "object") {
        issues.push({
          code: "DNA_SCHEMA_INVALID",
          message: `pulses[${pIdx}].trigger must be an object`,
          path: `${pPath}/trigger`,
        });
        return;
      }
      if (pulse.trigger.targetEntityId && !entityMap.has(pulse.trigger.targetEntityId)) {
        issues.push({
          code: "DNA_REF_NOT_FOUND",
          message: `Pulse targetEntityId '${pulse.trigger.targetEntityId}' not found.`,
          path: `${pPath}/trigger/targetEntityId`,
        });
      }

      if (!Array.isArray(pulse.guards) || !Array.isArray(pulse.mutations) || !Array.isArray(pulse.emits)) {
        issues.push({
          code: "DNA_SCHEMA_INVALID",
          message: `pulses[${pIdx}] requires guards, mutations and emits arrays`,
          path: pPath,
        });
        return;
      }

      pulse.guards.forEach((g, gIdx) => {
        this.validateExpression(g, `${pPath}/guards/${gIdx}`, propertyIndex, issues, true);
      });

      pulse.mutations.forEach((mut, mIdx) => {
        const mPath = `${pPath}/mutations/${mIdx}`;
        const target = propertyIndex.get(mut.targetPropertyId);
        if (!target) {
          issues.push({
            code: "DNA_REF_NOT_FOUND",
            message: `Mutation targetPropertyId '${mut.targetPropertyId}' not found.`,
            path: `${mPath}/targetPropertyId`,
          });
          return;
        }

        // FÖRBUD: Computed eller StateMachine-bunden enum får ALDRIG muteras direkt (§5.6, §5.7, AT-20)
        if (target.prop.type === "Computed") {
          issues.push({
            code: "DNA_TYPE_MISMATCH",
            message: `Cannot mutate Computed property '${target.propName}'.`,
            path: `${mPath}/targetPropertyId`,
          });
        }
        if (machineBoundProperties.has(mut.targetPropertyId)) {
          issues.push({
            code: "DNA_TYPE_MISMATCH",
            message: `Property '${target.propName}' is bound to a StateMachine and cannot be modified via Pulse mutation.`,
            path: `${mPath}/targetPropertyId`,
          });
        }

        // Typkontroll av operation (§5.6, AT-06)
        const pType = target.prop.type;
        if (
          (mut.operation === "INCREMENT" || mut.operation === "DECREMENT" || mut.operation === "MULTIPLY") &&
          pType !== "Number" &&
          pType !== "Currency" &&
          pType !== "Percentage"
        ) {
          issues.push({
            code: "DNA_TYPE_MISMATCH",
            message: `Operation '${mut.operation}' is not valid on property type '${pType}'.`,
            path: `${mPath}/operation`,
            expectedType: "Number | Currency | Percentage",
            actualType: pType,
          });
        }
        if (mut.operation === "TOGGLE" && pType !== "Boolean") {
          issues.push({
            code: "DNA_TYPE_MISMATCH",
            message: `Operation 'TOGGLE' is only valid on Boolean properties.`,
            path: `${mPath}/operation`,
            expectedType: "Boolean",
            actualType: pType,
          });
        }
        if (mut.operation === "APPEND" && pType !== "Text" && pType !== "RichText") {
          issues.push({
            code: "DNA_TYPE_MISMATCH",
            message: `Operation 'APPEND' is only valid on Text or RichText properties.`,
            path: `${mPath}/operation`,
            expectedType: "Text | RichText",
            actualType: pType,
          });
        }

        this.validateExpression(mut.value, `${mPath}/value`, propertyIndex, issues, false);
      });

      pulse.emits.forEach((emit, eIdx) => {
        const ePath = `${pPath}/emits/${eIdx}`;
        if (emit.atom === "Atom.Bridge.Invoke" && (!emit.bridgeId || !bridgeIds.has(emit.bridgeId))) {
          issues.push({
            code: "DNA_REF_NOT_FOUND",
            message: `Atom.Bridge.Invoke requires a valid bridgeId.`,
            path: `${ePath}/bridgeId`,
          });
        }
        for (const [key, expr] of Object.entries(emit.payload)) {
          this.validateExpression(expr, `${ePath}/payload/${key}`, propertyIndex, issues, false);
        }
      });
    });

    // 7. Validera Linser rekursivt (AT-05, AT-16)
    const validateLens = (lens: DNAWorkspace["lenses"][number], path: string, depth: number) => {
      if (lens == null || typeof lens !== "object") {
        issues.push({
          code: "DNA_SCHEMA_INVALID",
          message: `Lens at ${path} must be an object`,
          path,
        });
        return;
      }
      if (depth > 3) {
        issues.push({
          code: "DNA_SCHEMA_INVALID",
          message: `Lens nesting depth exceeds budget (max 3).`,
          path,
        });
      }
      if (!entityMap.has(lens.bindEntityId)) {
        issues.push({
          code: "DNA_REF_NOT_FOUND",
          message: `Lens bindEntityId '${lens.bindEntityId}' not found.`,
          path: `${path}/bindEntityId`,
        });
      }
      if (!Array.isArray(lens.projections)) {
        issues.push({
          code: "DNA_SCHEMA_INVALID",
          message: `Lens projections must be an array`,
          path: `${path}/projections`,
        });
        return;
      }
      lens.projections.forEach((proj, prIdx) => {
        if (proj == null || typeof proj !== "object") {
          issues.push({
            code: "DNA_SCHEMA_INVALID",
            message: `projections[${prIdx}] must be an object`,
            path: `${path}/projections/${prIdx}`,
          });
          return;
        }
        if (proj.bindPropertyId && !propertyIndex.has(proj.bindPropertyId)) {
          issues.push({
            code: "DNA_REF_NOT_FOUND",
            message: `Projection bindPropertyId '${proj.bindPropertyId}' not found.`,
            path: `${path}/projections/${prIdx}/bindPropertyId`,
          });
        }
      });
      lens.childLenses?.forEach((child, cIdx) => {
        validateLens(child, `${path}/childLenses/${cIdx}`, depth + 1);
      });
    };
    dna.lenses.forEach((l, idx) => validateLens(l, `/lenses/${idx}`, 0));

    return {
      valid: issues.length === 0,
      issues,
      propertyIndex,
      machineBoundProperties,
    };
  }

  private static validateExpression(
    expr: Expression,
    path: string,
    propertyIndex: Map<Id, { entityId: Id; propName: string; prop: EntityProperty }>,
    issues: ValidationIssue[],
    inGuardContext: boolean
  ): PropertyType | "Unknown" {
    switch (expr.kind) {
      case "literal":
        if (typeof expr.value === "number" && !Number.isFinite(expr.value)) {
          issues.push({
            code: "DNA_TYPE_MISMATCH",
            message: `NaN or Infinity is not allowed in literals.`,
            path,
          });
        }
        return expr.valueType;

      case "ref": {
        const target = propertyIndex.get(expr.propertyId);
        if (!target) {
          issues.push({
            code: "DNA_REF_NOT_FOUND",
            message: `Expression references unknown propertyId '${expr.propertyId}'.`,
            path: `${path}/propertyId`,
          });
          return "Unknown";
        }
        return target.prop.type === "Computed" ? (target.prop.resultType ?? "Number") : target.prop.type;
      }

      case "unary":
        if (expr.operator === "NOT" && inGuardContext) {
          // §5.4: NOT är avstängd för platta guards i MVP
          issues.push({
            code: "DNA_SCHEMA_INVALID",
            message: `Unary operator 'NOT' is disabled in MVP guards.`,
            path,
          });
        }
        this.validateExpression(expr.operand, `${path}/operand`, propertyIndex, issues, inGuardContext);
        return "Boolean";

      case "binary": {
        const leftType = this.validateExpression(expr.left, `${path}/left`, propertyIndex, issues, inGuardContext);
        const rightType = this.validateExpression(expr.right, `${path}/right`, propertyIndex, issues, inGuardContext);

        if (expr.operator === "IN" && expr.right.kind !== "array") {
          issues.push({
            code: "DNA_TYPE_MISMATCH",
            message: `Right operand of 'IN' must be an array expression.`,
            path: `${path}/right`,
            expectedType: "ArrayExpr",
            actualType: expr.right.kind,
          });
        }

        if (
          (expr.operator === ">" || expr.operator === "<" || expr.operator === ">=" || expr.operator === "<=") &&
          leftType !== "Unknown" &&
          leftType !== "Number" &&
          leftType !== "Currency" &&
          leftType !== "Percentage" &&
          leftType !== "Time"
        ) {
          issues.push({
            code: "DNA_TYPE_MISMATCH",
            message: `Comparison operator '${expr.operator}' cannot be applied to '${leftType}'.`,
            path,
            expectedType: "Number | Currency | Percentage | Time",
            actualType: leftType,
          });
        }
        return "Boolean";
      }

      case "call": {
        const argTypes = expr.args.map((a, i) =>
          this.validateExpression(a, `${path}/args/${i}`, propertyIndex, issues, inGuardContext)
        );
        if (expr.function === "OVERLAPS") {
          if (argTypes.length !== 2 || (argTypes[0] !== "DateRange" && argTypes[0] !== "Unknown")) {
            issues.push({
              code: "DNA_TYPE_MISMATCH",
              message: `OVERLAPS requires exactly two DateRange arguments.`,
              path,
              expectedType: "DateRange",
              actualType: argTypes.join(", "),
            });
          }
          return "Boolean";
        }
        return "Number";
      }

      case "array":
        expr.items.forEach((item, i) =>
          this.validateExpression(item, `${path}/items/${i}`, propertyIndex, issues, inGuardContext)
        );
        return "Unknown";
    }
  }

  /** Topologisk cykelsökning (DFS) för Computed-formler (AT-07) */
  private static validateComputedDAG(
    propertyIndex: Map<Id, { entityId: Id; propName: string; prop: EntityProperty }>,
    issues: ValidationIssue[]
  ): void {
    const deps = new Map<Id, Set<Id>>();

    const collectRefs = (expr: Expression, acc: Set<Id>) => {
      if (expr.kind === "ref") acc.add(expr.propertyId);
      else if (expr.kind === "unary") collectRefs(expr.operand, acc);
      else if (expr.kind === "binary") {
        collectRefs(expr.left, acc);
        collectRefs(expr.right, acc);
      } else if (expr.kind === "call") expr.args.forEach((a) => collectRefs(a, acc));
      else if (expr.kind === "array") expr.items.forEach((i) => collectRefs(i, acc));
    };

    for (const [propId, entry] of propertyIndex.entries()) {
      if (entry.prop.type === "Computed" && entry.prop.formula) {
        const refSet = new Set<Id>();
        collectRefs(entry.prop.formula, refSet);
        deps.set(propId, refSet);
      }
    }

    const state = new Map<Id, "VISITING" | "VISITED">();
    const dfs = (current: Id): boolean => {
      const st = state.get(current);
      if (st === "VISITING") return true; // Cykel hittad!
      if (st === "VISITED") return false;

      state.set(current, "VISITING");
      for (const next of deps.get(current) ?? []) {
        if (dfs(next)) return true;
      }
      state.set(current, "VISITED");
      return false;
    };

    for (const propId of deps.keys()) {
      if (dfs(propId)) {
        issues.push({
          code: "DNA_SCHEMA_INVALID",
          message: `Formula dependency cycle detected involving Computed property '${propId}'.`,
          path: `/entities/computed/${propId}`,
        });
        break;
      }
    }
  }

  public static toErrorResponse(requestId: string, issue: ValidationIssue): EngineErrorResponse {
    return {
      requestId,
      error: {
        code: issue.code,
        message: issue.message,
        severity: "ERROR",
        path: issue.path,
        expectedType: issue.expectedType,
        actualType: issue.actualType,
        retryable: false,
        detailsRedacted: true,
      },
    };
  }
}