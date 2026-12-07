import React from 'react';
import { useNavigate } from 'react-router-dom';
import { useAuth } from '../../context/AuthContext';
import { PermissionDeniedState } from '../../components/glass/PermissionDeniedState';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';

export interface RequireSuperadminProps {
  children: React.ReactNode;
}

/**
 * Route protection wrapper requiring the active session to hold role === 'superadmin'.
 * Renders PermissionDeniedState with a redirect to login if unauthorized.
 */
export const RequireSuperadmin: React.FC<RequireSuperadminProps> = ({ children }) => {
  const { user, loading } = useAuth();
  const navigate = useNavigate();

  if (loading) {
    return (
      <div className="p-8 max-w-7xl mx-auto space-y-4">
        <SkeletonLoader height={100} className="w-full rounded-2xl" />
        <SkeletonLoader height={240} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (user?.role !== 'superadmin') {
    return (
      <div className="min-h-[70vh] flex items-center justify-center p-6">
        <PermissionDeniedState
          title="SuperAdmin Privileges Required"
          message="Your active session does not possess SuperAdmin privileges. Please log in with a designated administrator account."
          backLabel="Go to Login"
          onBack={() => navigate('/superadmin/login')}
        />
      </div>
    );
  }

  return <>{children}</>;
};
