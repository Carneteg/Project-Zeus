/**
 * Guide filkarta composition — same wiring as client-app/main.tsx shell.
 * Vite still boots client-app/; this module is the guide-path entry.
 */
import { useState } from "react";
import { IntentBox } from "./IntentBox";
import { DeltaPatchBox } from "./DeltaPatchBox";
import { PolymorphicEngine } from "./PolymorphicEngine";
import { ControlBar, XRayInspector } from "./ControlBarAndXRay";
import { usePolymorphicStream } from "./usePolymorphicStream";

export interface AppProps {
  apiBaseUrl?: string;
  workspaceId?: string;
}

export function App(props: AppProps) {
  const apiBaseUrl = props.apiBaseUrl ?? "";
  const workspaceId = props.workspaceId ?? "ws_demo";
  const [xrayOpen, setXrayOpen] = useState(true);
  const [genesisLocked, setGenesisLocked] = useState(true);
  const { state: stream, switchPersona, updateNodeProperty, mergeTelemetry } =
    usePolymorphicStream({ apiBaseUrl, initialPersona: "admin" });

  return (
    <main className="shell">
      <ControlBar
        apiBaseUrl={apiBaseUrl}
        persona={stream.persona}
        activeRevision={stream.projection?.workspaceRevision}
        connected={stream.connected}
        xrayOpen={xrayOpen}
        onSwitchPersona={switchPersona}
        onToggleXray={() => setXrayOpen((v) => !v)}
        onRestored={() => undefined}
      />
      <div className="shell-body">
        <div className="shell-main">
          <IntentBox
            apiBase={apiBaseUrl}
            genesisLocked={genesisLocked}
            onProjected={() => setGenesisLocked(true)}
            onTelemetry={mergeTelemetry}
          />
          <DeltaPatchBox
            apiBase={apiBaseUrl}
            workspaceId={workspaceId}
            onTelemetry={mergeTelemetry}
          />
          <PolymorphicEngine
            projection={stream.projection}
            bridgeResults={stream.lastBridgeResults}
            onMutateProperty={(nodeId, propertyId, value) => {
              void updateNodeProperty(nodeId, propertyId, value).catch(() => {});
            }}
          />
        </div>
        {xrayOpen ? (
          <XRayInspector
            apiBaseUrl={apiBaseUrl}
            telemetry={stream.lastTelemetry}
            streamGeneration={stream.streamGeneration}
          />
        ) : null}
      </div>
    </main>
  );
}

export default App;
