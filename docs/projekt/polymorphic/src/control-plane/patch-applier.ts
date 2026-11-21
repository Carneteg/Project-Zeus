/**
 * Guide §5 filename — PatchControlPlane lives in patch-control-plane.ts.
 * Re-export so imports match CURSOR_MASTER_BUILD_GUIDE filkarta.
 */
export {
  PatchControlPlane,
  PatchControlError,
  type CommitResult,
} from "./patch-control-plane";
