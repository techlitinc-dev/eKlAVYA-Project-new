/**
 * Phase 10.2 — React hook wrapping AiProcessingController
 */

import { useEffect, useRef, useState, useCallback } from 'react';
import { useAuth } from '../context/AuthContext';
import {
  AiProcessingController,
  AiProcessingState,
  AiProcessingControllerOptions,
} from '../controllers/aiProcessingController';
import { AnalyticsReport } from '../types/analytics';

export interface UseAiProcessingControllerProps {
  testId?: string;
  onComplete?: (report: AnalyticsReport) => void;
  options?: Omit<AiProcessingControllerOptions, 'onStateChange' | 'onComplete'>;
}

export function useAiProcessingController({
  testId,
  onComplete,
  options,
}: UseAiProcessingControllerProps) {
  const { session } = useAuth();
  const studentId = session?.studentId || session?.student_id || session?.child_id || session?.userId || '';

  const controllerRef = useRef<AiProcessingController | null>(null);

  if (!controllerRef.current) {
    controllerRef.current = new AiProcessingController({
      ...options,
      onComplete,
    });
  }

  const [state, setState] = useState<AiProcessingState>(controllerRef.current.getState());

  useEffect(() => {
    const controller = controllerRef.current;
    if (!controller) return;

    const unsubscribe = controller.subscribe((updatedState) => {
      setState(updatedState);
    });

    if (testId && studentId) {
      controller.startProcessing({ testId, studentId });
    } else if (!testId) {
      controller.startProcessing({ testId: '', studentId });
    }

    return () => {
      controller.cancel();
      unsubscribe();
    };
  }, [testId, studentId]);

  const retry = useCallback(() => {
    controllerRef.current?.retry();
  }, []);

  const cancel = useCallback(() => {
    controllerRef.current?.cancel();
  }, []);

  return {
    state,
    retry,
    cancel,
  };
}
