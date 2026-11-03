import { QueryClient } from "@tanstack/react-query";
import { createRouter } from "@tanstack/react-router";
import { routeTree } from "./routeTree.gen";

// Keep visited data around: switching browser tabs or navigating away and back
// must not wipe the app and force everything to reload. Queries stay fresh for
// 5 minutes, cached data lives 30 minutes, and refocusing a tab does not
// trigger refetches.
const STALE_TIME = 5 * 60 * 1000;

export const getRouter = () => {
  const queryClient = new QueryClient({
    defaultOptions: {
      queries: {
        staleTime: STALE_TIME,
        gcTime: 30 * 60 * 1000,
        refetchOnWindowFocus: false,
        retry: 1,
      },
    },
  });

  const router = createRouter({
    routeTree,
    context: { queryClient },
    scrollRestoration: true,
    defaultPreloadStaleTime: STALE_TIME,
  });

  return router;
};
