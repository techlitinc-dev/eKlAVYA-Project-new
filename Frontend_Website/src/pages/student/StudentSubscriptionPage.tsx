import React from 'react';
import { Crown } from 'lucide-react';
import { useStudentIdentity } from '../../context/useStudentIdentity';
import { SubscriptionPlansPanel } from '../../components/subscription/SubscriptionPlansPanel';

export const StudentSubscriptionPage: React.FC = () => {
  const studentId = useStudentIdentity();

  if (!studentId) {
    return (
      <div className="max-w-lg mx-auto py-16 text-center text-sm text-slate-400">
        Please sign in with a student account to view Subscription &amp; Plans.
      </div>
    );
  }

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-extrabold text-white flex items-center gap-2">
          <Crown className="w-6 h-6 text-purple-400" />
          Subscription &amp; Plans
        </h1>
        <p className="text-xs text-slate-400 mt-1">
          Compare Free and Premium plans, upgrade securely via Razorpay, and manage your billing and payment history.
        </p>
      </div>
      <SubscriptionPlansPanel role="student" accountId={studentId} />
    </div>
  );
};

export default StudentSubscriptionPage;
