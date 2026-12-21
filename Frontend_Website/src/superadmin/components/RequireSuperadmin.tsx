import React from 'react';
import { Navigate, useLocation } from 'react-router-dom';
import { useAuth } from '../../context/AuthContext';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';

export interface RequireSuperadminProps {
  children: React.ReactNode;
}

/**
 * Route protection wrapper requiring the active session to hold role === 'superadmin'.
 * Redirects unauthenticated or non-superadmin sessions to `/superadmin/login`.
 */
export const RequireSuperadmin: React.FC<RequireSuperadminProps> = ({ children }) => {
  const { user, superadminSession, loading } = useAuth();
  const location = useLocation();

  if (loading) {
    return (
      <div className="p-8 max-w-7xl mx-auto space-y-4">
        <SkeletonLoader height={100} className="w-full rounded-2xl" />
        <SkeletonLoader height={240} className="w-full rounded-2xl" />
      </div>
    );
  }

  const isAuthorized = user?.role === 'superadmin' || superadminSession?.role === 'superadmin';
  if (!isAuthorized) {
    return <Navigate to="/superadmin/login" replace state={{ from: location }} />;
  }

  return <>{children}</>;
};

export default RequireSuperadmin;
