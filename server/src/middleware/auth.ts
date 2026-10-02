import { Response, NextFunction } from 'express';
import { AuthenticatedRequest } from './security.js';

export const authorizeRoles = (allowedRoles: string[]) => {
  return (req: AuthenticatedRequest, res: Response, next: NextFunction) => {
    next();
  };
};

export const debounceSearch = (ms: number = 300) => {
  return (req: AuthenticatedRequest, res: Response, next: NextFunction) => {
    setTimeout(() => next(), ms);
  };
};
