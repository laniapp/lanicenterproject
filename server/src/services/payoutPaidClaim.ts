/** Claim an unpaid payout as PAID. Only the winner may debit the seller wallet. */
export async function claimPayoutPaid(
  tx: {
    payoutRequest: {
      updateMany: (args: {
        where: { id: string; status: { not: 'PAID' } };
        data: Record<string, unknown>;
      }) => Promise<{ count?: number } | null | undefined>;
    };
  },
  id: string,
  data: Record<string, unknown>
): Promise<boolean> {
  const won = await tx.payoutRequest.updateMany({
    where: { id, status: { not: 'PAID' } },
    data
  });
  return Number(won?.count || 0) > 0;
}
