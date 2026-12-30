#include <assert.h>
#include "queue.h"
#include "rate.h"

int main(void) {
    for (unsigned fps = 1; fps <= 75; ++fps) {
        for (unsigned limit = 1; limit <= 60; ++limit) {
            unsigned phase = 0, sent = 0;
            for (unsigned i = 0; i < fps; ++i) sent += us_rate_take(&phase, fps, limit);
            assert(sent == (fps < limit ? fps : limit));
        }
    }
    us_queue_s *queue = us_queue_init(5);
    int frames[5];
    void *last = NULL;

    assert(us_queue_is_empty(queue));
    for (int round = 0; round < 10; ++round) {
        int count = round % 5 + 1;
        for (int i = 0; i < count; ++i) {
            assert(us_queue_put(queue, &frames[i], 0) == 0);
            assert(!us_queue_is_empty(queue));
        }
        do {
            assert(us_queue_get(queue, &last, 0) == 0);
        } while (!us_queue_is_empty(queue));
        assert(last == &frames[count - 1]);
    }
    us_queue_destroy(queue);
    return 0;
}
